# Experimental: a compact model on which Vertigo can branch.
#
# In model.jl, Σ_k x[k, i] = 1 as soon as no item is covered twice, even when the columns are
# fractional: branching on it does not separate fractional solutions. Ryan and Foster branch on two items being in the same bin or not. Vertigo branches on original
# variables, so this model adds one per pair: t[k, p] = 1 if the items of pair p are both in
# bin k. Its sum over the bins is 0 or 1 in an integer solution, and Vertigo's branches on it,
# <= 0 and >= 1, are the "apart" and "together" of Ryan and Foster.
#
# With all the pairs that fit in a bin, a master solution where these sums are integral has
# integral columns, so the search is complete.
#
# Reference   D. Ryan and B. Foster. An integer programming approach to scheduling. In
#             Computer Scheduling of Public Transport, pages 269-280. North-Holland, 1981.

"""
    compatible_pairs(inst) -> Vector{Tuple{Int,Int}}

The pairs of items that fit together in a bin.
"""
function compatible_pairs(inst)
    n = length(inst.w)
    return [(i, j) for i in 1:n for j in (i + 1):n if inst.w[i] + inst.w[j] <= inst.C]
end

"""
    build_pair_model(inst, pairs; nb_bins) -> Model

The model of model.jl with the variables `t[k, p]` for the pairs of items `pairs`. Items are
packed exactly once, which the argument of Ryan and Foster needs.
"""
function build_pair_model(inst, pairs; nb_bins = length(inst.w))
    (; C, w) = inst
    I = eachindex(w)
    P = eachindex(pairs)
    K = identical(:bins, nb_bins)

    model = Model()
    @variable(model, x[k in K, i in I], Bin)
    @variable(model, y[k in K], Bin)
    @variable(model, t[k in K, p in P], Bin)    # t[k, p] = 1 if bin k holds both items of p
    @constraint(model, knapsack[k in K], sum(w[i] * x[k, i] for i in I) <= C * y[k])
    @constraint(model, cover[i in I], sum(x[k, i] for k in K) == 1)
    # t[k, p] = x[k, i] x[k, j]
    @constraint(model, first_item[k in K, p in P], t[k, p] <= x[k, pairs[p][1]])
    @constraint(model, second_item[k in K, p in P], t[k, p] <= x[k, pairs[p][2]])
    @constraint(model, both_items[k in K, p in P],
        t[k, p] >= x[k, pairs[p][1]] + x[k, pairs[p][2]] - 1)
    @objective(model, Min, sum(y[k] for k in K))
    return model
end

function decompose_pair_model(model)
    decomposition, _ = @dantzig_wolfe model begin
        x[k, _] => subproblem(k)
        t[k, _] => subproblem(k)
        y[k] => setup(k)
        knapsack[k] => subproblem(k)
        first_item[k, _] => subproblem(k)
        second_item[k, _] => subproblem(k)
        both_items[k, _] => subproblem(k)
        cover[_] => master()
    end
    return decomposition
end
