# Benchmark runner.
#
#   julia --project=. tools/bench.jl --set quick|full|<name> [--time-limit S] [--threads 1]
#       [--branching yes|no] [--pricer dp|mip]
#
# <name> is a folder of instances/bpplib/, for instance hard28. Writes
# results/<UTC timestamp>-<set>.csv and .json, and prints a table per instance set.
using Dates
using JSON
using Printf
include("../run.jl")

const ROOT = dirname(@__DIR__)
const QUICK = [
    "falkenauer_u/Falkenauer_u120_00", "falkenauer_u/Falkenauer_u250_00",
    "falkenauer_u/Falkenauer_u500_00", "falkenauer_u/Falkenauer_u1000_00",
    "falkenauer_t/Falkenauer_t60_00", "falkenauer_t/Falkenauer_t120_00",
    "falkenauer_t/Falkenauer_t249_00",
    "scholl_1/N1C1W1_A", "scholl_2/N2W1B1R0", "scholl_3/HARD0"
]
const COLUMNS = [
    "instance", "set", "n", "m", "status", "time_s", "root_lp", "root_time_s", "dual_bound",
    "primal_bound", "bks", "bks_optimal", "gap_pct", "gap_to_bks_pct", "nodes", "bfd",
    "irup", "closed_by", "vertigo_version", "julia_version", "cpu"
]

function read_bks()
    rows = split.(readlines(joinpath(ROOT, "benchmark", "bks.csv"))[2:end], ",")
    return Dict(row[1] => (value = parse(Int, row[3]), optimal = row[4] == "true") for row in rows)
end

# `name` is quick, full or a folder of instances/bpplib/.
function instance_paths(name)
    folder = joinpath(ROOT, "instances", "bpplib")
    if name == "quick"
        return [joinpath(folder, "$instance.txt") for instance in QUICK]
    end
    sets = name == "full" ? readdir(folder) : [name]
    return [path for set in sets for path in readdir(joinpath(folder, set); join = true)]
end

gap_pct(upper, lower) = 100 * (upper - lower) / upper

# The step that made the bounds meet: the area bound when the root LP was cut, the root LP with the constructive heuristics, the
# restricted master heuristic at the root of the search, or branching.
function closed_by(result)
    if !is_closed(result)
        return nothing
    elseif isnothing(result.lp)
        return "area bound"
    elseif isnothing(result.search)
        return "root"
    end
    return result.nodes <= 1 ? "restricted master" : "branching"
end

function bench_row(inst, set, result, bks, machine)
    primal = length(result.bins)
    dual = lower_bound(result)
    # The integer round-up property: the LP value rounded up is the optimum.
    has_irup = isnothing(result.lp) || !bks.optimal ? nothing : round_up(result.lp) == bks.value
    values = Dict{String,Any}(
        "instance" => inst.name, "set" => set,
        "n" => length(inst.w), "m" => length(unique(inst.w)),
        "status" => is_closed(result) ? "optimal" : "open",
        "time_s" => round(result.time; digits = 2),
        "root_lp" => result.lp, "root_time_s" => round(result.root_time; digits = 2),
        "dual_bound" => dual, "primal_bound" => primal,
        "bks" => bks.value, "bks_optimal" => bks.optimal,
        "gap_pct" => gap_pct(primal, dual), "gap_to_bks_pct" => gap_pct(primal, bks.value),
        "nodes" => result.nodes, "bfd" => length(best_fit_decreasing(inst)),
        "irup" => has_irup, "closed_by" => closed_by(result)
    )
    return merge(values, machine)
end

# A lower bound above the BKS, or a solution better than a proved optimum, is a bug.
function check_against_bks(row)
    if row["dual_bound"] > row["bks"] || (row["bks_optimal"] && row["primal_bound"] < row["bks"])
        error("$(row["instance"]): bounds $(row["dual_bound"]) and $(row["primal_bound"]) " *
            "contradict the BKS $(row["bks"])")
    end
end

# The version of Vertigo that runs, with its commit when it is a local checkout.
function vertigo_version()
    version, folder = string(pkgversion(Vertigo)), pkgdir(Vertigo)
    if ispath(joinpath(folder, ".git"))
        commit = readchomp(`git -C $folder describe --always --dirty --exclude "*"`)
        return "$version+$commit"
    end
    return version
end

function machine_info()
    cpu = replace(Sys.cpu_info()[1].model, "," => " ")
    return Dict("vertigo_version" => vertigo_version(), "julia_version" => string(VERSION), "cpu" => cpu)
end

cell(value) = isnothing(value) ? "" : string(value)

function write_results(rows, base)
    open("$base.csv", "w") do io
        println(io, join(COLUMNS, ","))
        for row in rows
            println(io, join((cell(row[column]) for column in COLUMNS), ","))
        end
    end
    open(io -> JSON.print(io, rows, 2), "$base.json", "w")
end

function print_set_table(rows)
    println("\n| Set | Instances | IRUP | Primal = BKS | Closed by the root | by the restricted " *
        "master | by branching | Open | Mean time (s) | Max time (s) |")
    println("|---|---|---|---|---|---|---|---|---|---|")
    for set in unique(row["set"] for row in rows)
        of_set = filter(row -> row["set"] == set, rows)
        times = [row["time_s"] for row in of_set]
        nb_closed_by(step) = count(row -> row["closed_by"] == step, of_set)
        @printf("| %s | %d | %d | %d | %d | %d | %d | %d | %.2f | %.2f |\n", set, length(of_set),
            count(row -> row["irup"] === true, of_set),
            count(row -> row["primal_bound"] == row["bks"], of_set),
            nb_closed_by("root"), nb_closed_by("restricted master"), nb_closed_by("branching"),
            nb_closed_by(nothing), sum(times) / length(times), maximum(times))
    end
end

function parse_bench_args(args)
    options = Dict("set" => "quick", "time-limit" => "600", "threads" => "1",
        "branching" => "no", "pricer" => "dp")
    for (flag, value) in Iterators.partition(args, 2)
        haskey(options, flag[3:end]) || error("unknown option $flag")
        options[flag[3:end]] = value
    end
    options["threads"] == "1" || error("only --threads 1 is supported")
    solver_options = (
        time_limit = parse(Float64, options["time-limit"]),
        branching = options["branching"] == "yes", use_mip = options["pricer"] == "mip"
    )
    return options["set"], solver_options
end

# Run every step once, so that the first instance does not pay for the compilation.
function _compile(solver_options)
    inst = read_instance(joinpath(ROOT, "instances", "example.txt"))
    solve(inst; solver_options...)
    search = solver_options.branching ? search_pair_model : search_compact_model
    search(inst, [[i] for i in eachindex(inst.w)], 60.0)
end

function bench(args)
    set, solver_options = parse_bench_args(args)
    bks = read_bks()
    machine = machine_info()
    _compile(solver_options)
    mkpath(joinpath(ROOT, "results"))
    stamp = Dates.format(now(UTC), "yyyymmddTHHMMSS") * "Z"
    base = joinpath(ROOT, "results", "$stamp-$set")
    rows = Dict{String,Any}[]
    for path in instance_paths(set)
        inst = read_instance(path)
        result = solve(inst; solver_options...)
        row = bench_row(inst, basename(dirname(path)), result, bks[inst.name], machine)
        check_against_bks(row)
        push!(rows, row)
        write_results(rows, base)    # after each instance: an interrupted run keeps its rows
        @printf("%-22s %-17s LP %12.6f  bounds %4d %4d  BKS %4d  nodes %4d  %8.2f s\n", inst.name,
            something(row["closed_by"], "open"), something(result.lp, NaN), row["dual_bound"], row["primal_bound"],
            row["bks"], result.nodes, result.time)
        flush(stdout)
    end
    print_set_table(rows)
    println("\nWritten: $base.csv and .json")
end

if abspath(PROGRAM_FILE) == @__FILE__
    bench(ARGS)
end
