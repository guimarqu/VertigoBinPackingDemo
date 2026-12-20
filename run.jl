# Solve one instance: puts together the model, the pricer and the primal heuristics.
#
#   julia --project=. run.jl INSTANCE [--items N] [--time-limit S] [--mip]
using HiGHS
using JuMP
using Vertigo
import MathOptInterface as MOI
# Internal functions of Vertigo, which has no public way to read the columns of an integer
# solution of identical subproblems yet (Vertigo.jl#155).
using Vertigo.Branching: bp_pool
using Vertigo.Reformulation: mapped_original_var

include("model.jl")
include("pricers/knapsack_dp.jl")
include("tools/read_instance.jl")
include("tools/best_fit.jl")
include("tools/check_solution.jl")

"""
What a run proved and found. `bins` is a checked solution; `lp` is the root LP value, or
`nothing` if it was not solved in time.
"""
struct BinPackingResult
    bins::Vector{Vector{Int}}
    dual_bound::Float64
    lp::Union{Nothing,Float64}
    root_time::Float64    # seconds of the root column generation, without the heuristic
    time::Float64         # seconds of the whole run
    nodes::Int
end

# Vertigo checks its dual bounds up to this tolerance: a bound this close above an integer
# is that integer. The LP values of the AI set are 1e-6 above an integer.
const BOUND_TOL = 1e-4
round_up(bound) = ceil(Int, bound - BOUND_TOL)

lower_bound(result) = round_up(result.dual_bound)
is_closed(result) = lower_bound(result) >= length(result.bins)

"""
    solve_root(decomposition; silent = true) -> ColGenOutput

Solve the master LP by column generation, and nothing else.
"""
function solve_root(decomposition; silent = true)
    workspace = ColGenWorkspace(decomposition, ColGenConfig(; silent, max_cg_iterations = 100_000))
    return run_column_generation(silent ? workspace : ColGenLoggerWorkspace(workspace))
end

"""
    jump_decomposition(inst; nb_bins) -> (model, DWReformulation)

The decomposition of `inst` with HiGHS for the master LP and, until a pricer is set, for the
pricing MIP.
"""
function jump_decomposition(inst; nb_bins = length(inst.w))
    model = build_model(inst; nb_bins)
    set_optimizer(model, HiGHS.Optimizer)
    set_silent(model)
    return model, decompose(model)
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
    solve_at_root(inst; time_limit = 600.0, use_mip = false) -> BinPackingResult

Best-fit decreasing, then the root LP, then the restricted master heuristic: an integer
program over the columns generated, when the first two do not close the instance.
"""
function solve_at_root(inst; time_limit = 600.0, use_mip = false)
    start = time()
    bins = best_fit_decreasing(inst)
    model, decomposition = jump_decomposition(inst)
    variables = bin_variables(model)
    # Vertigo calls `primal_heuristic` after column generation and before the restricted
    # master heuristic: it only reads the clock here.
    root_end = Ref(Inf)
    read_clock(_) = (root_end[] = time(); nothing)
    config = BranchCutPriceConfig(;
        # Without rounding, column generation converges to the LP value.
        colgen = ColGenConfig(;
            silent = true, integer_objective = false, max_cg_iterations = 100_000
        ),
        node_limit = 1, time_limit, rmp_time_ratio = Inf, rmp_time_limit = 60.0,
        initial_solution = external_solution(variables, bins), primal_heuristic = read_clock
    )
    workspace = BranchCutPriceWorkspace(decomposition, config)
    if !use_mip
        # After the workspace: building it checks the initial solution against the model of
        # the subproblem, which the pricer replaces (Vertigo.jl#182).
        pricer = bin_pricer(inst; max_columns = nb_columns_per_call(inst))
        set_pricer!(pricer, decomposition, variables)
    end
    output = run_branch_and_price(workspace)
    stop = time()

    found = incumbent_bins(decomposition, workspace, output, variables)
    if length(found) < length(bins)
        bins = found
    end
    check_solution(inst, bins)
    return BinPackingResult(
        # The area bound holds even if the time runs out before any dual bound is proved.
        bins, max(output.best_dual_bound, sum(inst.w) / inst.C), output.root_lp_value,
        min(root_end[], stop) - start, stop - start, output.nodes_explored
    )
end

# A solution in the format of `initial_solution`: one dictionary per bin.
function external_solution(variables, bins)
    y = variables[end]
    return [
        merge(Dict(variables[i] => 1.0 for i in items), Dict(y => 1.0)) for items in bins
    ]
end

"""
    incumbent_bins(decomposition, workspace, output, variables) -> Vector{Vector{Int}}

The items of each bin of the best solution of a branch-and-price run. The master covers each
item at least once: an item in several bins is kept in the first one.
"""
function incumbent_bins(decomposition, workspace, output, variables)
    pool = columns(bp_pool(workspace.ws))
    item_of = Dict(x => i for (i, x) in enumerate(variables[1:(end - 1)]))
    is_packed = falses(length(item_of))
    bins = Vector{Int}[]
    for (column_variable, nb_copies) in output.incumbent.non_zero_integral, _ in 1:nb_copies
        column = pool[column_variable]
        items = Int[]
        for (variable, _) in column_nonzero_entries(column)
            original = mapped_original_var(decomposition, column_sp_id(column), variable)
            i = get(item_of, original, 0)    # 0 for y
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
  --items N        keep N items spread over the instance
  --time-limit S   seconds (default: 600)
  --mip            price with a HiGHS MIP instead of the dynamic program
"""

function parse_args(args)
    options = Dict{String,Any}("mip" => false, "time-limit" => 600.0)
    k = 1
    while k <= length(args)
        arg = args[k]
        if arg == "--items" && k < length(args)
            options["items"] = parse(Int, args[k + 1])
            k += 1
        elseif arg == "--time-limit" && k < length(args)
            options["time-limit"] = parse(Float64, args[k + 1])
            k += 1
        elseif arg == "--mip"
            options["mip"] = true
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
    time_limit = options["time-limit"]
    report(inst, solve_at_root(inst; time_limit, use_mip = options["mip"]))
    return 0
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
