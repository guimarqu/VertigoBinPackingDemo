# Write the instances of BPPLIB as JSON in benchmark/instances/, and their published solutions
# in benchmark/solutions/. Called by fetch_instances.sh.
#
#   julia --project=. benchmark/convert_instances.jl [NAME...]
#
# NAME is an instance or a set of bks.csv. Without one, a few instances of every set.
import JSON

const ROOT = dirname(@__DIR__)
include(joinpath(ROOT, "model.jl"))
include(joinpath(ROOT, "tools", "read_instance.jl"))
include(joinpath(ROOT, "tools", "heuristics.jl"))

const DEFAULT = [
    "Falkenauer_u120_00", "Falkenauer_u250_00", "Falkenauer_t60_00", "Falkenauer_t120_00",
    "N1C1W1_A", "N2C1W1_A", "N1W1B1R0", "N2W1B1R0", "HARD0", "Waescher_TEST0014",
    "Schwerin1_BPP1", "Schwerin2_BPP1", "Hard28_BPP14", "Hard28_BPP119",
    "201_2500_DI_0", "201_2500_NR_0",
]

function write_instance(path, inst)
    data = (; inst.name, inst.C, inst.w, nb_bins = length(best_fit_decreasing(inst)))
    write(path, JSON.json(data))
    return nothing
end

"""
    published_bins(inst, path) -> Vector{Vector{Int}}

The items of each bin of a solution of VPSolver published by BPPLIB, or an empty vector if
`path` holds none. A line `2 x [i=1, i=3]` is two bins with the first and the third weight,
numbered in the order of the instance without repetition.
"""
function published_bins(inst, path)
    weights = unique(inst.w)
    items_left = [findall(==(w), inst.w) for w in weights]
    bins = Vector{Int}[]
    for line in eachline(path)
        pattern = match(r"^\s*(\d+) x \[(i=.*)\]", line)
        if !isnothing(pattern)
            ranks = [parse(Int, m[1]) for m in eachmatch(r"i=(\d+)", pattern[2])]
            for _ in 1:parse(Int, pattern[1])
                # VPSolver may cover an item more often than needed.
                push!(bins, [popfirst!(items_left[r]) for r in ranks if !isempty(items_left[r])])
            end
        end
    end
    return bins
end

function main(names)
    selected = isempty(names) ? DEFAULT : names
    published = joinpath(ROOT, "instances", "bpplib_solutions")
    mkpath(joinpath(@__DIR__, "solutions"))
    write_instance(joinpath(@__DIR__, "warmup.json"),
        read_instance(joinpath(ROOT, "instances", "example.txt")))
    nb_written = 0
    for set in readdir(joinpath(ROOT, "instances", "bpplib"); join = true)
        for path in readdir(set; join = true)
            inst = read_instance(path)
            if inst.name in selected || basename(set) in selected
                write_instance(joinpath(@__DIR__, "instances", "$(inst.name).json"), inst)
                nb_written += 1
                solution = joinpath(published, "$(inst.name)_Results_VPS.txt")
                bins = isfile(solution) ? published_bins(inst, solution) : Vector{Int}[]
                if !isempty(bins)
                    write(joinpath(@__DIR__, "solutions", "$(inst.name).json"), JSON.json(bins))
                end
            end
        end
    end
    println(nb_written, " instances written to benchmark/instances")
    return nothing
end

main(ARGS)
