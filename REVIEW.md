# Review of the demo before restructuring

State reviewed: commit 466b48e, with Vertigo bf376be, Julia 1.12.2, HiGHS.jl
1.29.1, on one Cortex-X925 core. Nothing was changed during the review.

## README commands, run again

| Command | README | Measured |
|---|---|---|
| `fetch_instances.sh` | 160 instances | 160 instances |
| `reference.jl u120_00 14` | LP 5.6, IP 6 | LP 5.6, IP 6 |
| `reference.jl u120_00 18` | LP 7.1515, IP 8 | LP 7.1515, IP 8 |
| `reference.jl u120_00 14 5` | infeasible | infeasible |
| `binpacking.jl u120_00 --items 14` | LP 5.6 (three times) | 5.6, 5.6, 5.6 |
| `binpacking.jl u120_00 --items 18` | LP 7.1515 (three times) | 7.151515151515151, three times |
| `binpacking.jl u120_00 --items 14 --bins 5` | `master_infeasible` | `master_infeasible`, three times |
| `binpacking.jl t60_00` | LP 20.0; 57 / 45 / 44 s | LP 20.0; 19 / 11 / 11 s |
| `binpacking.jl u120_00` | LP 47.266; 86 / 87 / 86 s | LP 47.26595744…; 36 / 31 / 31 s |

Times are compact / patterns / by hand. The machines differ (README: M3 Pro), so
they say nothing about a regression. `Falkenauer_t120_00` and
`Falkenauer_u250_00`, which the README reports without the compact formulation,
were not run again.

## Findings

### Bugs

1. **"Known limits" lists limits that no longer exist.** Checked by running them:
   - #126 (a bin must cost less than 10000): the pattern master with a bin cost of
     20001 on three items of weight 5, capacity 10, gives 30001.5 = 1.5 × 20001.
   - #127 (a profile without a feasible pattern stops column generation): a profile
     of capacity -1 next to a normal one now gives LP 1.0.
   - #128 (nodes closed as integral without branching): Vertigo now reports
     `BRANCHING_INCOMPLETE` for them. Bin packing still has no branching rule on
     `x`, but the reason given in the README is out of date.
2. **"The same root LP value, to within 1e-11" is not what is measured.** On
   u120_00 the spread is 5.9e-11. The script itself only checks 1e-6.
3. **`--items` or `--bins` without a value** ends in a `BoundsError` instead of the
   usage message.

### Debt

4. **No test suite.** The comparison of the formulations only runs by hand.
5. **No solution is checked, or even shown.** Column generation meets integer
   solutions on the way (24 bins on t60_00, 58 on u120_00, in the log) and the demo
   drops them, so it has no primal bound.
6. **The showcase is hidden.** `binpacking.jl` mixes the instance, the reader, three
   formulations, the solver call, the report and the command line. The compact model
   is 18 lines out of 227.
7. **Pricing is a MIP**, which takes nearly all the time. `KnapsackPricer` accepts the
   hand-built subproblem (LP 1.5 on the toy above) but rejects the compact one: with
   `setup(k)`, the row is `Σ w x - C y <= 0`, whose `y` has a negative weight. The
   compact model needs its own pricer.
8. **Downloads are not verified.** The commit is pinned, but there is no checksum.
9. **`reference.jl` includes the whole script in a module** to hide its `@main`.
   Splitting the reader from the command line removes the trick.
10. **Optima are copied by hand in the README**, without saying which BPPLIB file they
    come from.

### Cosmetic

11. Links mix `nablarise/Vertigo.jl` and `guimarqu/Vertigo.jl`.
12. `patterns.jl` has unused generality for this demo: `eltype` and `show` methods,
    lower convexity rows, several families per master.
13. The compact model does not call `set_silent`, unlike the other two.

### Readability of the model

14. The compact model reads well. What needs a comment is that `K` has a single
    element and that `y` is the setup variable; both are explained in the README only.
15. The README presents three formulations as equals. A new reader needs one.

## Workarounds

No workaround for a Vertigo bug is left in the code. `patterns.jl` is not a
workaround but a modelling proposal (#124), which Vertigo closed as not planned.

## Proposal: keep the other two formulations, as a test

Move the patterns and the hand-built decomposition to `test/formulations/`.

- **By hand** is the only check of what the DML compiles the compact model to.
- **Patterns** reaches the same master by a third route and costs nothing to keep, but
  it documents a proposal that Vertigo does not plan to adopt, so it must not be
  presented to readers as a way to write the model.

The alternative is to delete patterns: it is the larger file (317 lines) and the
hand-built version already covers the consistency check. It is kept because the
equality of the three root LPs is an acceptance criterion of this demo. Nothing is
deleted.
