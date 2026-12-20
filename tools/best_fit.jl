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
