# Independent reference, without Vertigo: enumerate every subset of items that fits in a bin,
# then solve the master LP and IP over all of them with HiGHS. For small instances only: there
# are 2^items subsets.
#
#   julia --project=. tools/reference.jl INSTANCE [ITEMS [BINS]]
using JuMP
using HiGHS

"""
    reference(inst; nb_bins) -> (lp, ip, nb_patterns)

The optimal values of the master LP and IP over all the patterns of `inst`, or `nothing` in
place of a value when the problem is infeasible with `nb_bins` bins.
"""
function reference(inst; nb_bins = length(inst.w))
    patterns = _enumerate_patterns(inst)
    lp = _solve_master(inst, patterns, nb_bins; integer = false)
    ip = _solve_master(inst, patterns, nb_bins; integer = true)
    return lp, ip, length(patterns)
end

function _enumerate_patterns(inst)
    items = eachindex(inst.w)
    subsets = ([i for i in items if isodd(mask >> (i - 1))] for mask in 1:(2^length(items) - 1))
    return [subset for subset in subsets if sum(inst.w[subset]) <= inst.C]
end

function _solve_master(inst, patterns, nb_bins; integer)
    master = Model(HiGHS.Optimizer)
    set_silent(master)
    # HiGHS has one thread pool per process: every model must ask for the same size.
    set_attribute(master, "threads", 1)
    @variable(master, λ[eachindex(patterns)] >= 0, integer = integer)
    @constraint(master, [i in eachindex(inst.w)],
        sum(λ[p] for p in eachindex(patterns) if i in patterns[p]) >= 1)
    @constraint(master, sum(λ) <= nb_bins)
    @objective(master, Min, sum(λ))
    optimize!(master)
    if termination_status(master) == INFEASIBLE
        return nothing
    end
    @assert is_solved_and_feasible(master)
    return objective_value(master)
end

if abspath(PROGRAM_FILE) == @__FILE__
    include(joinpath(@__DIR__, "..", "model.jl"))
    include(joinpath(@__DIR__, "read_instance.jl"))
    function main(args)
        inst = read_instance(args[1])
        if length(args) >= 2
            inst = keep_items(inst, parse(Int, args[2]))
        end
        nb_bins = length(args) >= 3 ? parse(Int, args[3]) : length(inst.w)
        lp, ip, nb_patterns = reference(inst; nb_bins)
        println("items=$(length(inst.w)) bins=$nb_bins capacity=$(inst.C) ",
            "patterns=$nb_patterns LP=$(something(lp, "infeasible")) ",
            "IP=$(something(ip, "infeasible"))")
    end
    main(ARGS)
end
