using JuMP
using Vertigo

"""
One bin packing instance: pack every item into as few bins as possible.
"""
struct BinPackingInstance
    name::String
    C::Int            # capacity of a bin, in the unit of the weights
    w::Vector{Int}    # w[i]: weight of item i
end

"""
    build_model(inst; nb_bins) -> Model

The compact model, written for one representative bin that stands for up to
`nb_bins` identical ones (default: one bin per item, which is always enough).
"""
function build_model(inst; nb_bins = length(inst.w))
    (; C, w) = inst
    I = eachindex(w)
    # K has a single element k, which stands for all the bins: in the master, a sum over
    # K is a sum over every bin used. JuMP only sees one bin, so `optimize!(model)` does
    # not solve the problem; the decomposition does.
    K = identical(:bins, nb_bins)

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

"""
    decompose(model) -> DWReformulation

One subproblem, the content of a bin; the master covers the items.
"""
function decompose(model)
    decomposition, _ = @dantzig_wolfe model begin
        x[k, _] => subproblem(k)
        # y is the setup variable: a column counts as one bin when its y is 1.
        y[k] => setup(k)
        knapsack[k] => subproblem(k)
        cover[_] => master()
    end
    return decomposition
end
