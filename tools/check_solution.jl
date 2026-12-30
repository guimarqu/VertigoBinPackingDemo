# Independent check of a solution: uses the data of the instance and nothing from Vertigo.

"""
    check_solution(inst, bins) -> Int

Return the number of bins of a solution, recomputed. `bins[b]` lists the items of bin `b`.
Throws an `ArgumentError` unless every item is in exactly one bin, no bin is empty and no bin
is over the capacity.
"""
function check_solution(inst, bins)
    nb_copies = zeros(Int, length(inst.w))
    for (b, items) in enumerate(bins)
        isempty(items) && throw(ArgumentError("bin $b is empty"))
        for i in items
            checkbounds(Bool, inst.w, i) || throw(ArgumentError("bin $b holds item $i, unknown"))
            nb_copies[i] += 1
        end
        load = sum(inst.w[i] for i in items)
        load <= inst.C || throw(ArgumentError("bin $b weighs $load, over the capacity $(inst.C)"))
    end
    wrong = findall(!=(1), nb_copies)
    isempty(wrong) || throw(ArgumentError("items $wrong are not packed exactly once"))
    return length(bins)
end
