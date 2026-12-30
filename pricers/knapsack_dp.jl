# Pricing of a bin: a 0-1 knapsack solved by dynamic programming over the capacity.
#
# Problem     min c_y y + Σ_i c_i x_i   s.t.  Σ_i w_i x_i <= C y,  x and y binary
#             which is 0 for the empty bin, and c_y - (best profit Σ_i -c_i x_i) otherwise.
# Complexity  O(C Σ_v min(m_v, ⌊C / v⌋)) with m_v items of weight v, at most O(n C).
#             At most ⌊C / v⌋ items of weight v fit in a bin, so only the most profitable
#             ones can be in an optimal solution: this is the bounded knapsack.
# Reference   S. Martello and P. Toth. Knapsack Problems: Algorithms and Computer
#             Implementations. Wiley, 1990. Sections 2.6 (0-1) and 3 (bounded).
#
# Vertigo's `KnapsackPricer` does not apply: it rejects the row Σ w_i x_i - C y <= 0, where
# the setup variable y has a negative weight.
using Vertigo

"""
    KnapsackDP(w, C)

The knapsack of weights `w` (positive integers) and capacity `C`, with the memory of its
dynamic program. The table holds up to n (C + 1) bytes, 80 MB on the largest instances of
BPPLIB, and pricing solves hundreds of knapsacks: it is allocated once.
"""
mutable struct KnapsackDP
    const w::Vector{Int}
    const C::Int
    best::Vector{Float64}        # best[c + 1]: best profit of weight at most c so far
    previous::Vector{Float64}    # the same, before the current item
    const taken::Matrix{Bool}    # taken[c + 1, k]: best[c + 1] uses the k-th item
end

function KnapsackDP(w, C)
    return KnapsackDP(w, C, zeros(C + 1), zeros(C + 1), Matrix{Bool}(undef, C + 1, length(w)))
end

"""
    solve_knapsack_dp!(dp, profits; capacity = dp.C) -> (profit, items)

A subset of items of weight at most `capacity <= dp.C`, with the largest total profit.
Profits are any real numbers.
"""
function solve_knapsack_dp!(dp, profits; capacity = dp.C)
    candidates = fill_table!(dp, profits)
    return dp.best[capacity + 1], read_items(dp, candidates, capacity)
end

# Solve the knapsack for every capacity up to `dp.C`: afterwards, `dp.best[c + 1]` is the best
# profit for capacity c, and `read_items` gives the items. Returns the items considered.
function fill_table!(dp, profits)
    candidates = _useful_items(profits, dp.w, dp.C)
    fill!(dp.best, 0.0)
    for (k, i) in enumerate(candidates)
        dp.best, dp.previous = dp.previous, dp.best
        _add_item!(dp.best, view(dp.taken, :, k), dp.previous, profits[i], dp.w[i])
    end
    return candidates
end

function read_items(dp, candidates, capacity)
    items = Int[]
    c = capacity
    for k in reverse(eachindex(candidates))
        if dp.taken[c + 1, k]
            push!(items, candidates[k])
            c -= dp.w[candidates[k]]
        end
    end
    return items
end

# The items that can be in an optimal solution: of positive profit, and among the ⌊C / v⌋
# most profitable ones of their weight v.
function _useful_items(profits, w, C)
    candidates = filter(i -> profits[i] > 0 && w[i] <= C, eachindex(profits))
    sort!(candidates; by = i -> (w[i], -profits[i]))
    useful = Int[]
    rank = 0    # of the item among those of its weight
    for (k, i) in enumerate(candidates)
        is_same_weight = k > 1 && w[candidates[k - 1]] == w[i]
        rank = is_same_weight ? rank + 1 : 1
        if rank * w[i] <= C
            push!(useful, i)
        end
    end
    return useful
end

function _add_item!(best, taken, previous, profit, weight)
    @inbounds @simd for c in 1:weight
        best[c] = previous[c]
        taken[c] = false
    end
    @inbounds @simd for c in (weight + 1):length(best)
        with_item = previous[c - weight] + profit
        taken[c] = with_item > previous[c]
        best[c] = ifelse(with_item > previous[c], with_item, previous[c])
    end
    return nothing
end

"""
    bin_pricer(inst; max_columns = 1) -> Function

The pricing function of a bin of `inst`, for `set_pricer!` with the variables in the order
`[x[k, 1], ..., x[k, n], y[k]]`.

The first column is optimal and gives the bound. With `max_columns > 1`, the knapsack is
solved again on the items left, as long as it finds an improving column: the columns of one
call share no item, so the master can use them together.
"""
function bin_pricer(inst; max_columns = 1)
    n = length(inst.w)
    dp = KnapsackDP(inst.w, inst.C)
    return function (query)
        profits = -query.costs[1:n]
        cost_y = query.costs[n + 1]
        columns = Vector{Float64}[]
        bound = 0.0    # of the empty bin
        is_improving = true
        while is_improving && length(columns) < max_columns
            profit, items = solve_knapsack_dp!(dp, profits)
            is_improving = cost_y - profit < -1e-9
            if isempty(columns)
                bound = min(0.0, cost_y - profit)
            end
            if isempty(columns) || is_improving
                push!(columns, _bin_column(n, items))
            end
            profits[items] .= 0.0
        end
        return OracleAnswer(columns, bound)
    end
end

# The values of x and y for a bin that holds `items`.
function _bin_column(n, items)
    column = zeros(n + 1)
    column[items] .= 1.0
    column[n + 1] = 1.0
    return column
end
