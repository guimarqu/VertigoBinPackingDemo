# Solve the root of one instance: model.jl, decomposed and solved by Vertigo.
using HiGHS
include("model.jl")
include("tools/read_instance.jl")

"""
    solve_root(decomposition; silent = true) -> ColGenOutput

Solve the master LP by column generation.
"""
function solve_root(decomposition; silent = true)
    workspace = ColGenWorkspace(decomposition, ColGenConfig(; silent))
    return run_column_generation(silent ? workspace : ColGenLoggerWorkspace(workspace))
end

"""
    root_decomposition(inst; nb_bins) -> DWReformulation

The decomposition of `inst`, ready to solve: HiGHS for the master LP and for pricing.
"""
function root_decomposition(inst; nb_bins = length(inst.w))
    model = build_model(inst; nb_bins)
    set_optimizer(model, HiGHS.Optimizer)
    set_silent(model)
    return decompose(model)
end

const USAGE = """
usage: julia --project=. run.jl INSTANCE [--items N] [--bins K] [--log]

  INSTANCE    a file in the BPP format of BPPLIB
  --items N   keep N items spread over the instance
  --bins K    at most K bins (default: one per item)
  --log       print the column generation log
"""

function parse_args(args)
    options = Dict{String,Any}("log" => false)
    k = 1
    while k <= length(args)
        arg = args[k]
        if arg in ("--items", "--bins") && k < length(args)
            options[arg[3:end]] = parse(Int, args[k + 1])
            k += 1
        elseif arg == "--log"
            options["log"] = true
        elseif startswith(arg, "-") || haskey(options, "path")
            return nothing
        else
            options["path"] = arg
        end
        k += 1
    end
    return haskey(options, "path") ? options : nothing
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
    nb_bins = get(options, "bins", length(inst.w))
    println(inst.name, ": ", length(inst.w), " items, capacity ", inst.C,
        ", at most ", nb_bins, " bins")
    elapsed = @elapsed output = solve_root(
        root_decomposition(inst; nb_bins); silent = !options["log"]
    )
    println("status      ", output.status)
    println("root LP     ", something(output.master_lp_obj, "-"))
    println("dual bound  ", something(output.incumbent_dual_bound, "-"))
    println("time        ", round(elapsed; digits = 1), " s")
    return 0
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
