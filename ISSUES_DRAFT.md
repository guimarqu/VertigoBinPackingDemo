# Issue drafts for Vertigo.jl

Not posted. Checked with Vertigo bf376be, HiGHS.jl 1.29.1 and Julia 1.12.2.

## 1. Branch on pairs of variables of identical subproblems (Ryan-Foster)

Related: #19 (additional branching rules), #128 (the limitation is now reported).

**Problem.** In a set partitioning master over identical subproblems, the projection of the
columns on the original variables is integral while the columns are not, so no branching rule
applies. The search ends with `BRANCHING_INCOMPLETE`. On the problem below, three items of
weight 1 in bins of capacity 2, it ends without any solution, although two bins are enough:

```julia
using JuMP, HiGHS, Vertigo
K = identical(:bins, 3)
model = Model(HiGHS.Optimizer); set_silent(model)
@variable(model, x[k in K, i in 1:3], Bin)
@variable(model, y[k in K], Bin)
@constraint(model, knapsack[k in K], sum(x[k, i] for i in 1:3) <= 2 * y[k])
@constraint(model, cover[i in 1:3], sum(x[k, i] for k in K) == 1)
@objective(model, Min, sum(1.5 * y[k] for k in K))    # not an integer: no rounding of the bound
decomposition, _ = @dantzig_wolfe model begin
    x[k, _] => subproblem(k)
    y[k] => setup(k)
    knapsack[k] => subproblem(k)
    cover[_] => master()
end
output = run_branch_and_price(BranchCutPriceWorkspace(decomposition, BranchCutPriceConfig()))
println(output.status, ", bound ", output.best_dual_bound, ", incumbent ", output.incumbent)
```

Output: `BRANCHING_INCOMPLETE, bound 3.0, incumbent nothing`. The optimum is 3.0, two bins.

**Workaround.** VertigoBinPackingDemo adds one binary variable per pair of items to the
subproblem, the product of the two item variables (`branching/pair_model.jl`). Branching on its
sum over the copies is the Ryan-Foster rule. It is exact, but every pair becomes a subproblem
variable (16000 pairs for 200 items) whose reduced cost is recomputed at every iteration,
although only the pairs branched on have a non-zero dual.

**Expected.** A branching rule on a pair of subproblem variables `(i, j)`: "together" or
"apart". Vertigo computes the value of a pair from the columns, without a variable for it, and
the pricer receives the active pairs only, with their duals.

## 2. Comment for #182: the order of the calls avoids the error

`set_pricer!` called **after** `BranchCutPriceWorkspace(decomposition, config)` works with
`initial_solution`: the solution is checked against the model of the subproblem when the
workspace is built, and the pricer replaces the model afterwards. A `primal_heuristic` that
returns a solution should still fail, since it is checked during the search; this was not tried.
If this order is meant to be supported, the documentation could give it as the workaround.

## Already reported, not drafted again

- #227, wrong bound or status when the time limit falls in Phase 0 or 1 of column generation.
  Guard: `proved_root` in `run.jl` and `tools/complete_runs.jl`. `test/test_time_limit.jl`
  triggers the bug by making a pricing call end after the limit, with a bin cost of 20001. One
  of its tests expects Vertigo to be wrong: when it fails, the bug is fixed and the guard can go.
