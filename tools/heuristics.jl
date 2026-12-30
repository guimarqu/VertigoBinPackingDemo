# Two constructive heuristics. Both return the items of each bin.

"""
    best_fit_decreasing(inst) -> Vector{Vector{Int}}

The items of each bin of the best-fit decreasing heuristic: items by decreasing weight, each
in the fullest bin where it fits, or in a new one.
"""
function best_fit_decreasing(inst)
    bins = Vector{Int}[]
    room = Int[]    # capacity left in each bin
    for i in sortperm(inst.w; rev = true)
        fitting = filter(b -> room[b] >= inst.w[i], eachindex(room))
        if isempty(fitting)
            push!(bins, Int[])
            push!(room, inst.C)
            b = length(bins)
        else
            b = argmin(b -> room[b], fitting)
        end
        push!(bins[b], i)
        room[b] -= inst.w[i]
    end
    return bins
end

"""
    fullest_bins(inst) -> Vector{Vector{Int}}

Fill the bins one after the other: the heaviest item left, then the items left that fill the
bin the most, by dynamic programming. This is the minimum bin slack idea of J. Gupta and
J. Ho (A new heuristic algorithm for the one-dimensional bin-packing problem, Production
Planning & Control, 10(6):598-603, 1999). Needs pricers/knapsack_dp.jl.
"""
function fullest_bins(inst)
    dp = KnapsackDP(inst.w, inst.C)
    # Among the fillings of the same weight, prefer few heavy items: light ones are easier to
    # place later. The bonus of a bin is below 1, so it never beats a unit of weight.
    profits = [w + 0.5 * (w / inst.C)^2 for w in inst.w]
    bins = Vector{Int}[]
    for i in sortperm(inst.w; rev = true)
        if profits[i] > 0    # not packed yet
            profits[i] = 0.0
            _, others = solve_knapsack_dp!(dp, profits; capacity = inst.C - inst.w[i])
            profits[others] .= 0.0
            push!(bins, [i; others])
        end
    end
    return bins
end
