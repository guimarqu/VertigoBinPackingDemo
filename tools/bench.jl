# Benchmark runner.
#
#   julia --project=. tools/bench.jl --set quick|full|<name> [--time-limit S] [--threads 1]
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
    "irup", "closed_by", "vertigo_commit", "julia_version", "cpu"
]

function read_bks()
    rows = split.(readlines(joinpath(ROOT, "instances", "bks.csv"))[2:end], ",")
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
        "irup" => has_irup, "closed_by" => is_closed(result) ? "root" : nothing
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

function machine_info()
    commit = readchomp(`git -C $(joinpath(ROOT, "..", "Vertigo")) rev-parse --short HEAD`)
    cpu = replace(Sys.cpu_info()[1].model, "," => " ")
    return Dict("vertigo_commit" => commit, "julia_version" => string(VERSION), "cpu" => cpu)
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
    println("\n| Set | Instances | Optimal | Primal = BKS | IRUP | Mean time (s) | Max time (s) |")
    println("|---|---|---|---|---|---|---|")
    for set in unique(row["set"] for row in rows)
        of_set = filter(row -> row["set"] == set, rows)
        times = [row["time_s"] for row in of_set]
        @printf("| %s | %d | %d | %d | %d | %.2f | %.2f |\n", set, length(of_set),
            count(row -> row["status"] == "optimal", of_set),
            count(row -> row["primal_bound"] == row["bks"], of_set),
            count(row -> row["irup"] === true, of_set), sum(times) / length(times), maximum(times))
    end
end

function parse_bench_args(args)
    options = Dict("set" => "quick", "time-limit" => "600", "threads" => "1")
    for (flag, value) in Iterators.partition(args, 2)
        haskey(options, flag[3:end]) || error("unknown option $flag")
        options[flag[3:end]] = value
    end
    options["threads"] == "1" || error("only --threads 1 is supported")
    return options["set"], parse(Float64, options["time-limit"])
end

function bench(args)
    set, time_limit = parse_bench_args(args)
    bks = read_bks()
    machine = machine_info()
    solve_at_root(read_instance(joinpath(ROOT, "instances", "example.txt")))    # compile first
    mkpath(joinpath(ROOT, "results"))
    stamp = Dates.format(now(UTC), "yyyymmddTHHMMSS") * "Z"
    base = joinpath(ROOT, "results", "$stamp-$set")
    rows = Dict{String,Any}[]
    for path in instance_paths(set)
        inst = read_instance(path)
        result = solve_at_root(inst; time_limit)
        row = bench_row(inst, basename(dirname(path)), result, bks[inst.name], machine)
        check_against_bks(row)
        push!(rows, row)
        write_results(rows, base)    # after each instance: an interrupted run keeps its rows
        @printf("%-22s %-8s LP %12.6f  bounds %4d %4d  BKS %4d  %8.2f s\n", inst.name,
            row["status"], something(result.lp, NaN), row["dual_bound"], row["primal_bound"],
            row["bks"], result.time)
        flush(stdout)
    end
    print_set_table(rows)
    println("\nWritten: $base.csv and .json")
end

if abspath(PROGRAM_FILE) == @__FILE__
    bench(ARGS)
end
