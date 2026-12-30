# How the model of model.jl splits, for the branch-and-price of Vertigo.
using Vertigo

"""
    identical_bins(nb_bins) -> IdenticalBlock

The set of bins to give to `build_model` before `decompose`. It has a single element, which
stands for up to `nb_bins` identical bins: in the master, a sum over it is a sum over every bin
used. JuMP only sees one bin, so `optimize!(model)` does not solve the problem without the
decomposition.
"""
identical_bins(nb_bins) = identical(:bins, nb_bins)

"""
    decompose(model) -> DWReformulation

One subproblem, the content of a bin; the master covers the items. The model must be built on
`identical_bins`.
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
