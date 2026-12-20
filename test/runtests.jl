using Test
include("../run.jl")
include("../tools/reference.jl")
include("formulations/patterns.jl")
include("formulations/hand_built.jl")

const ROOT = dirname(@__DIR__)
const EXAMPLE = read_instance(joinpath(ROOT, "instances", "example.txt"))

function pattern_decomposition(inst, nb_bins)
    profile = BinProfile(inst.C, nb_bins, inst.w)
    return compile_master(pattern_master([profile], eachindex(inst.w)), HiGHS.Optimizer)
end

# The same decomposition, reached by three routes, and the compact one with both pricers.
formulations(inst, nb_bins) = [
    "compact" => () -> root_decomposition(inst; nb_bins, use_mip = true),
    "compact, dynamic program" => () -> root_decomposition(inst; nb_bins),
    "patterns" => () -> pattern_decomposition(inst, nb_bins),
    "by hand" => () -> hand_built_decomposition(inst, nb_bins)
]

include("test_formulations.jl")
include("test_pricer.jl")
include("test_solution.jl")
