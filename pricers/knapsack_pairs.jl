# Pricing of a bin of branching/pair_model.jl: a knapsack where some pairs of items have a cost
# on top of the items, once branching constraints act on them.
#
# Problem     min c_y y + Σ_i c_i x_i + Σ_p d_p x_i x_j   s.t.  Σ_i w_i x_i <= C y
# Method      A pair matters only if its cost d_p is not zero: the pairs that were branched
#             on. They link a few items into groups. The subsets of a group that fit in a bin
#             are enumerated with their pair costs, and the group becomes one choice among
#             them: the dynamic program of pricers/knapsack_dp.jl packs the other items, then
#             one choice per group is added for every capacity.
# Complexity  O(n C + C Σ_g |S_g|) with |S_g| the number of distinct weights of the feasible
#             subsets of group g. Their number can grow exponentially with the size of the
#             group: beyond `MAX_SUBSETS`, a HiGHS MIP solves the problem instead, and the call
#             returns a single column.
# Reference   H. Kellerer, U. Pferschy and D. Pisinger. Knapsack Problems. Springer, 2004.
#             Chapter 11 (multiple-choice knapsack).
using HiGHS
using JuMP
using Vertigo

const MAX_SUBSETS = 50_000
const MIP_TIME_LIMIT = 10.0    # seconds; the bound is valid even if the MIP stops early

# A subset of a group: what it adds to a bin.
struct GroupChoice
    weight::Int
    profit::Float64
    items::Vector{Int}
end

"""
    pair_pricer(inst, pairs; max_columns = 1) -> Function

The pricing function of a bin of the pair model, for `set_pricer!` with the variables in the
order `[x[k, 1], ..., x[k, n], y[k], t[k, 1], ..., t[k, P]]`. As with `bin_pricer`, the first
column is optimal and the columns of one call share no item.
"""
function pair_pricer(inst, pairs; max_columns = 1)
    n = length(inst.w)
    dp = KnapsackDP(inst.w, inst.C)
    pair_index = Dict(pair => p for (p, pair) in enumerate(pairs))
    return function (query)
        profits = -query.costs[1:n]
        cost_y = query.costs[n + 1]
        gains = Dict(    # of the pairs with a cost
            pairs[p] => -query.costs[n + 1 + p]
            for p in eachindex(pairs) if abs(query.costs[n + 1 + p]) > 1e-12
        )
        is_available = trues(n)
        columns = Vector{Float64}[]
        bound = 0.0    # of the empty bin
        is_improving = true
        while is_improving && length(columns) < max_columns
            profit, items, is_mip = solve_pair_knapsack!(dp, profits, gains, is_available)
            is_improving = cost_y - profit < -1e-9
            if isempty(columns)
                bound = min(0.0, cost_y - profit)
            end
            if isempty(columns) || is_improving
                push!(columns, _pair_column(n, pair_index, items))
            end
            is_available[items] .= false
            if is_mip
                break    # too slow to ask for more columns
            end
        end
        return OracleAnswer(columns, bound)
    end
end

function _pair_column(n, pair_index, items)
    column = zeros(n + 1 + length(pair_index))
    column[items] .= 1.0
    column[n + 1] = 1.0
    for i in items, j in items
        if i < j
            column[n + 1 + pair_index[(i, j)]] = 1.0
        end
    end
    return column
end

"""
    solve_pair_knapsack!(dp, profits, gains, is_available) -> (profit, items, is_mip)

The most profitable subset of the available items that fits in the knapsack `dp`, where
`gains[(i, j)]`, of any sign, is earned when items `i < j` are both taken. When the MIP had to
solve it, `is_mip` is true and `profit` is an upper bound on the best profit: it is the profit
of `items` only if the MIP finished.
"""
function solve_pair_knapsack!(dp, profits, gains, is_available)
    groups = [_group_choices(dp, profits, gains, filter(i -> is_available[i], group))
        for group in _linked_items(gains)]
    if any(isnothing, groups)
        return _solve_pair_mip(dp, profits, gains, is_available)..., true
    end

    single_profits = profits .* is_available
    for (i, j) in keys(gains)
        single_profits[i] = single_profits[j] = 0.0
    end
    candidates = fill_table!(dp, single_profits)
    best = dp.best[1:(dp.C + 1)]
    chosen = Vector{Int}[]    # chosen[g][c + 1]: the choice of group g for capacity c
    for choices in groups
        best, choice_at = _add_group(best, choices)
        push!(chosen, choice_at)
    end

    items = Int[]
    c = dp.C
    for g in reverse(eachindex(groups))
        choice = groups[g][chosen[g][c + 1]]
        append!(items, choice.items)
        c -= choice.weight
    end
    append!(items, read_items(dp, candidates, c))
    return best[dp.C + 1], items, false
end

# Take one choice of a group, for every capacity. The first choice is the empty one.
function _add_group(previous, choices)
    best = copy(previous)
    choice_at = ones(Int, length(previous))
    for s in 2:length(choices)
        (; weight, profit) = choices[s]
        @inbounds for c in (weight + 1):length(previous)
            value = previous[c - weight] + profit
            if value > best[c]
                best[c] = value
                choice_at[c] = s
            end
        end
    end
    return best, choice_at
end

# The connected components of the graph of the pairs: the groups of items.
function _linked_items(gains)
    neighbors = Dict{Int,Vector{Int}}()
    for (i, j) in keys(gains)
        push!(get!(neighbors, i, Int[]), j)
        push!(get!(neighbors, j, Int[]), i)
    end
    groups = Vector{Int}[]
    seen = Set{Int}()
    for start in sort!(collect(keys(neighbors)))
        if !(start in seen)
            push!(seen, start)
            group = [start]
            for i in group, j in neighbors[i]    # `group` grows while it is read
                if !(j in seen)
                    push!(seen, j)
                    push!(group, j)
                end
            end
            push!(groups, group)
        end
    end
    return groups
end

# The subsets of `group` that fit in the knapsack, the best one for each weight, the empty one
# first. `nothing` if there are more than `MAX_SUBSETS` subsets.
function _group_choices(dp, profits, gains, group)
    subsets = [GroupChoice(0, 0.0, Int[])]
    for i in group
        for s in 1:length(subsets)
            subset = subsets[s]
            if subset.weight + dp.w[i] <= dp.C
                gain = sum(j -> get(gains, minmax(i, j), 0.0), subset.items; init = 0.0)
                push!(subsets, GroupChoice(
                    subset.weight + dp.w[i], subset.profit + profits[i] + gain,
                    [subset.items; i]
                ))
            end
        end
        if length(subsets) > MAX_SUBSETS
            return nothing
        end
    end
    best_of_weight = Dict{Int,GroupChoice}()
    for subset in subsets[2:end]
        if subset.profit > get(best_of_weight, subset.weight, subsets[1]).profit
            best_of_weight[subset.weight] = subset
        end
    end
    return [subsets[1]; collect(values(best_of_weight))]
end

function _solve_pair_mip(dp, profits, gains, is_available)
    items = findall(is_available)
    linked = [pair => gain for (pair, gain) in gains if all(i -> is_available[i], pair)]
    model = Model(HiGHS.Optimizer)
    set_silent(model)
    set_attribute(model, "threads", 1)
    set_attribute(model, "mip_rel_gap", 0.0)
    set_time_limit_sec(model, MIP_TIME_LIMIT)
    @variable(model, x[items], Bin)
    @variable(model, 0 <= t[eachindex(linked)] <= 1)
    @constraint(model, sum(dp.w[i] * x[i] for i in items) <= dp.C)
    for (p, ((i, j), _)) in enumerate(linked)
        @constraint(model, t[p] <= x[i])
        @constraint(model, t[p] <= x[j])
        @constraint(model, t[p] >= x[i] + x[j] - 1)
    end
    @objective(model, Max, sum(profits[i] * x[i] for i in items) +
        sum(gain * t[p] for (p, (_, gain)) in enumerate(linked)))
    optimize!(model)
    primal_status(model) == FEASIBLE_POINT || error("pricing MIP: $(termination_status(model))")
    return objective_bound(model), filter(i -> value(x[i]) > 0.5, items)
end
