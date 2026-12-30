using JuMP

"""
One bin packing instance: pack every item into as few bins as possible.
"""
struct BinPackingInstance
    name::String
    C::Int            # capacity of a bin, in the unit of the weights
    w::Vector{Int}    # w[i]: weight of item i
end

"""
    build_model(inst; K) -> Model

The compact model, without a solver. `K` is the set of bins: by default one per item, which is
always enough. A solver that knows how to treat identical bins can pass its own set.
"""
function build_model(inst; K = eachindex(inst.w))
    (; C, w) = inst
    I = eachindex(w)

    model = Model()
    @variable(model, x[k in K, i in I], Bin)    # x[k, i] = 1 if item i is in bin k
    @variable(model, y[k in K], Bin)            # y[k] = 1 if bin k is used
    # The items of a bin fit in it, and a bin that is not used holds nothing.
    @constraint(model, knapsack[k in K], sum(w[i] * x[k, i] for i in I) <= C * y[k])
    # Every item is in at least one bin.
    @constraint(model, cover[i in I], sum(x[k, i] for k in K) >= 1)
    # Use as few bins as possible.
    @objective(model, Min, sum(y[k] for k in K))
    return model
end
