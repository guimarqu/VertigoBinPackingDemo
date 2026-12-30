# Solve one instance: puts together the model, the pricer and the primal heuristics.
#
#   julia --project=. run.jl INSTANCE [--branch] [--items N] [--time-limit S] [--mip]
using HiGHS
using JuMP
using Vertigo
import MathOptInterface as MOI
# Public but no longer exported by recent versions of Vertigo.
using Vertigo: BranchCutPriceWorkspace, ColGenWorkspace, optimal, run_branch_and_price,
    run_column_generation
# Internal names of Vertigo. The branching rule is the default one. For the others, Vertigo has no public way to read the columns of an integer
# solution of identical subproblems yet (Vertigo.jl#155).
using Vertigo.Branching: bp_pool, MostFractionalBranching
using Vertigo.Reformulation: mapped_original_var

include("model.jl")
include("decomposition.jl")
include("pricers/knapsack_dp.jl")
include("branching/pair_model.jl")
include("pricers/knapsack_pairs.jl")
include("tools/read_instance.jl")
include("tools/heuristics.jl")
include("tools/check_solution.jl")
include("tools/complete_runs.jl")

"""
What a run proved and found. `bins` is a checked solution; `lp` is the root LP value, or
`nothing` if the time ran out first. Nothing in it relies on a root that the time limit cut
(see tools/complete_runs.jl).
"""
struct BinPackingResult
    bins::Vector{Vector{Int}}
    dual_bound::Float64
    lp::Union{Nothing,Float64}
    root_time::Float64                   # seconds of the root column generation
    time::Float64                        # seconds of the whole run
    nodes::Int                           # of branch-and-price, 0 without a search
    search::Union{Nothing,String}        # how the search ended, `nothing` without one
end

# Vertigo checks its dual bounds up to this tolerance: a bound this close above an integer
# is that integer. The LP values of the AI set are 1e-6 above an integer.
const BOUND_TOL = 1e-4
round_up(bound) = ceil(Int, bound - BOUND_TOL)

lower_bound(result) = round_up(result.dual_bound)
is_closed(result) = lower_bound(result) >= length(result.bins)

"""
    solve_root(decomposition; time_limit = Inf) -> ColGenOutput

Solve the master LP by column generation, and nothing else.
"""
function solve_root(decomposition; time_limit = Inf)
    config = ColGenConfig(; silent = true, max_cg_iterations = 100_000, time_limit)
    return run_column_generation(ColGenWorkspace(decomposition, config))
end

"""
    proved_root(decomposition, time_limit) -> (lp, bound)

The root LP value and its dual bound, or `(nothing, -Inf)` if the time limit cut the run.
Vertigo can then report a wrong status and a wrong bound (Vertigo.jl#227).
"""
function proved_root(decomposition, time_limit)
    start = time()
    output = solve_root(decomposition; time_limit)
    if time() - start >= time_limit || output.status != optimal
        return nothing, -Inf
    end
    return output.master_lp_obj, output.incumbent_dual_bound
end

"""
    jump_decomposition(inst; nb_bins) -> (model, DWReformulation)

The decomposition of `inst` with HiGHS for the master LP and, until a pricer is set, for the
pricing MIP.
"""
function jump_decomposition(inst; nb_bins = length(inst.w))
    model = build_model(inst; K = identical_bins(nb_bins))
    set_highs!(model)
    return model, decompose(model)
end

# HiGHS has one thread pool per process: every model must ask for the same size.
function set_highs!(model)
    set_optimizer(model, HiGHS.Optimizer)
    set_silent(model)
    set_attribute(model, "threads", 1)
end

# The variables of the bin, in the order of `bin_pricer`.
function bin_variables(model)
    k = only(only(axes(model[:y])))
    n = length(axes(model[:x], 2))
    return [[model[:x][k, i] for i in 1:n]; model[:y][k]]
end

# More columns per pricing call mean fewer master LPs, but one dynamic program each: keep
# that work bounded on the sets with large capacities (Scholl 3, AI and ANI).
function nb_columns_per_call(inst)
    n = length(inst.w)
    return max(20, min(n, 10^8 ÷ (n * inst.C)))
end

"""
    root_decomposition(inst; nb_bins, use_mip = false) -> DWReformulation

The decomposition of `inst`, priced by `bin_pricer`, or by a HiGHS MIP with `use_mip`.
"""
function root_decomposition(inst; nb_bins = length(inst.w), use_mip = false)
    model, decomposition = jump_decomposition(inst; nb_bins)
    if !use_mip
        pricer = bin_pricer(inst; max_columns = nb_columns_per_call(inst))
        set_pricer!(pricer, decomposition, bin_variables(model))
    end
    return decomposition
end

"""
    solve(inst; branching = false, time_limit = 600.0, use_mip = false) -> BinPackingResult

Solve `inst` in three steps, as long as the bounds do not meet:
1. two constructive heuristics;
2. the root LP, whose value rounded up is a lower bound;
3. branch-and-price. On the model of model.jl it stops after the root node and Vertigo's
   restricted master heuristic, an integer program over the columns. With `branching`, it
   runs on the pair model, where branching is useful.

`use_mip` prices the root with a HiGHS MIP instead of the dynamic program, to compare them.
"""
function solve(inst; branching = false, time_limit = 600.0, use_mip = false)
    start = time()
    bins = argmin(length, (best_fit_decreasing(inst), fullest_bins(inst)))
    root_start = time()
    decomposition = root_decomposition(inst; use_mip)
    lp, root_bound = proved_root(decomposition, time_limit - (time() - start))
    root_time = time() - root_start
    # The area bound does not come from Vertigo: it holds even if the root was cut.
    dual_bound = max(sum(inst.w) / inst.C, root_bound)

    search, nodes = nothing, 0
    time_left = time_limit - (time() - start)
    if !isnothing(lp) && round_up(dual_bound) < length(bins) && time_left > 0
        output, found, is_proved = branching ?
            search_pair_model(inst, bins, time_left) : search_compact_model(inst, bins, time_left)
        search = is_proved ? string(output.status) : "cut at its root, proves nothing"
        nodes = output.nodes_explored
        if is_proved
            dual_bound = max(dual_bound, output.best_dual_bound)
        end
        bins = argmin(length, (bins, found))
    end
    check_solution(inst, bins)
    return BinPackingResult(bins, dual_bound, lp, root_time, time() - start, nodes, search)
end

# Both searches return the output of Vertigo, the items of each bin of its best solution, and
# whether the status and the bound of the output can be trusted.

function search_compact_model(inst, bins, time_limit)
    model, decomposition = jump_decomposition(inst)
    variables = bin_variables(model)
    pricer = bin_pricer(inst; max_columns = nb_columns_per_call(inst))
    # Branching on x is useless: Σ_k x[k, i] is 1, or above 1 for an item covered twice, which
    # a child node only forbids. Stop at the root and give the heuristic up to a minute.
    return _search(decomposition, variables, pricer, bins, time_limit;
        node_limit = 1, rmp_time_ratio = Inf)
end

# Each pair is a variable of the subproblem, with a reduced cost to update at every iteration.
const MAX_PAIRS = 50_000

function search_pair_model(inst, bins, time_limit)
    pairs = compatible_pairs(inst)
    if length(pairs) > MAX_PAIRS
        return search_compact_model(inst, bins, time_limit)
    end
    model = build_pair_model(inst, pairs)
    set_highs!(model)
    decomposition = decompose_pair_model(model)
    k = only(only(axes(model[:y])))
    variables = [bin_variables(model); [model[:t][k, p] for p in eachindex(pairs)]]
    pricer = pair_pricer(inst, pairs; max_columns = nb_columns_per_call(inst))
    return _search(decomposition, variables, pricer, bins, time_limit; pairs)
end

function _search(decomposition, variables, pricer, bins, time_limit; pairs = [], options...)
    n = length(variables) - 1 - length(pairs)
    strategy = CompleteRuns(MostFractionalBranching())
    config = BranchCutPriceConfig(;
        colgen = ColGenConfig(; silent = true, max_cg_iterations = 100_000),
        time_limit, initial_solution = external_solution(variables, n, pairs, bins),
        branching_strategy = strategy, options...
    )
    workspace = BranchCutPriceWorkspace(decomposition, config)
    # After the workspace: building it checks the initial solution against the model of the
    # subproblem, which the pricer replaces (Vertigo.jl#182).
    set_pricer!(pricer, decomposition, variables)
    output = run_branch_and_price(workspace)
    found = incumbent_bins(decomposition, workspace, output, variables[1:n])
    return output, found, strategy.is_root_complete[]
end

# A solution in the format of `initial_solution`: one dictionary per bin. `variables` holds the
# x of the `n` items, then y, then one variable per pair.
function external_solution(variables, n, pairs, bins)
    return map(bins) do items
        used = [items; n + 1; [n + 1 + p for (p, pair) in enumerate(pairs) if pair ⊆ items]]
        Dict(variables[v] => 1.0 for v in used)
    end
end

"""
    incumbent_bins(decomposition, workspace, output, x) -> Vector{Vector{Int}}

The items of each bin of the best solution of a branch-and-price run, where `x[i]` is the
variable of item `i`. The master of model.jl covers each item at least once: an item in
several bins is kept in the first one.
"""
function incumbent_bins(decomposition, workspace, output, x)
    pool = columns(bp_pool(workspace.ws))
    item_of = Dict(variable => i for (i, variable) in enumerate(x))
    is_packed = falses(length(item_of))
    bins = Vector{Int}[]
    for (column_variable, nb_copies) in output.incumbent.non_zero_integral, _ in 1:nb_copies
        column = pool[column_variable]
        items = Int[]
        for (variable, _) in column_nonzero_entries(column)
            original = mapped_original_var(decomposition, column_sp_id(column), variable)
            i = get(item_of, original, 0)    # 0 for another variable
            if i > 0 && !is_packed[i]
                push!(items, i)
                is_packed[i] = true
            end
        end
        if !isempty(items)
            push!(bins, items)
        end
    end
    return bins
end

# ── Command line ─────────────────────────────────────────────────────────────

const USAGE = """
usage: julia --project=. run.jl INSTANCE [options]

  INSTANCE         a file in the BPP format of BPPLIB
  --branch         branch on pairs of items if the root does not close (experimental)
  --items N        keep N items spread over the instance
  --time-limit S   seconds (default: 600)
  --mip            price the root with a HiGHS MIP instead of the dynamic program
"""

function parse_args(args)
    options = Dict{String,Any}("mip" => false, "branch" => false, "time-limit" => 600.0)
    k = 1
    while k <= length(args)
        arg = args[k]
        if arg == "--items" && k < length(args)
            options["items"] = parse(Int, args[k + 1])
            k += 1
        elseif arg == "--time-limit" && k < length(args)
            options["time-limit"] = parse(Float64, args[k + 1])
            k += 1
        elseif arg in ("--mip", "--branch")
            options[arg[3:end]] = true
        elseif startswith(arg, "-") || haskey(options, "path")
            return nothing
        else
            options["path"] = arg
        end
        k += 1
    end
    return haskey(options, "path") ? options : nothing
end

function report(inst, result)
    println("root LP      ", something(result.lp, "not solved"))
    println("lower bound  ", lower_bound(result))
    println("bins         ", length(result.bins), is_closed(result) ? " (optimal)" : "")
    if !isnothing(result.search)
        println("search       ", result.search, ", ", result.nodes, " nodes")
    end
    println("time         ", round(result.time; digits = 1), " s")
    if length(inst.w) <= 20
        for (b, items) in enumerate(result.bins)
            println("  bin $b: items ", join(sort(items), ", "), ", weights ",
                join(inst.w[sort(items)], " + "), " = ", sum(inst.w[items]))
        end
    end
end

function main(args)
    options = parse_args(args)
    if isnothing(options)
        print(USAGE)
        return 1
    end
    inst = read_instance(options["path"])
    if haskey(options, "items")
        inst = keep_items(inst, options["items"])
    end
    println(inst.name, ": ", length(inst.w), " items, capacity ", inst.C)
    report(inst, solve(inst; branching = options["branch"],
        time_limit = options["time-limit"], use_mip = options["mip"]))
    return 0
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
