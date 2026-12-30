# Vertigo bin packing demo

Bin packing with [Vertigo.jl](https://github.com/guimarqu/Vertigo.jl), to compare with the
published optima of [BPPLIB](https://github.com/mdelorme2/BPPLIB) on 2115 instances.

## The problem

We have items, each with a weight, and bins that all have the same capacity. Every item goes
in one bin, and the weight of a bin cannot exceed its capacity. How few bins are enough?

With items $i \in I$ of weight $w_i$, and bins $k$ of capacity $C$, let $x_{ki} = 1$ if item
$i$ is in bin $k$, and $y_k = 1$ if bin $k$ is used:

$$
\begin{aligned}
\min\ & \sum_k y_k \\
& \sum_i w_i x_{ki} \le C y_k && \forall k & \text{(knapsack)} \\
& \sum_k x_{ki} \ge 1 && \forall i & \text{(cover)} \\
& x_{ki},\ y_k \in \{0, 1\}
\end{aligned}
$$

## An example

`instances/example.txt` has 8 items and bins of capacity 10:

| Item | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|
| Weight | 6 | 6 | 5 | 4 | 4 | 4 | 3 | 2 |

```sh
julia --project=. run.jl instances/example.txt
```

Four bins are optimal:

```
bin 1  [ 6 (item 1) | 4 (item 4) ]        10
bin 2  [ 6 (item 2) | 4 (item 5) ]        10
bin 3  [ 5 (item 3) | 4 (item 6) ]         9
bin 4  [ 3 (item 7) | 2 (item 8) ]         5
```

Column generation gives the root LP value **3.5**, rounded up to **4**, which proves that
four bins are needed. The weights alone prove no more than 34 / 10 = 3.4.

The value 3.5 can be checked by hand. Seven items weigh 3 or more, and any three of them
weigh at least 3 + 4 + 4 = 11, so a bin holds at most two of them: at least 7 / 2 = 3.5 bins.

## The model

`model.jl` is the file to read.

```julia
K = identical(:bins, nb_bins)

@variable(model, x[k in K, i in I], Bin)    # x[k, i] = 1 if item i is in bin k
@variable(model, y[k in K], Bin)            # y[k] = 1 if bin k is used
@constraint(model, knapsack[k in K], sum(w[i] * x[k, i] for i in I) <= C * y[k])
@constraint(model, cover[i in I], sum(x[k, i] for k in K) >= 1)
@objective(model, Min, sum(y[k] for k in K))

@dantzig_wolfe model begin
    x[k, _] => subproblem(k)
    y[k] => setup(k)
    knapsack[k] => subproblem(k)
    cover[_] => master()
end
```

- The bins are identical, so `K` has a single element that stands for all of them. JuMP alone
  would solve a problem with one bin: `optimize!(model)` does not solve bin packing, the
  decomposition does.
- **A column** is the content of one bin: a set of items that fit together.
- **The master** picks columns so that every item is covered, with as few bins as possible.
- **Pricing** looks for the bin that improves the master the most. It is a knapsack, where the
  profit of an item is the dual value of its cover row.
- `setup(k)` says that a column counts as a bin only when its `y` is 1.

Two other constructions of the same decomposition, in `test/formulations/`, check this one:
the three give the same root LP value to within 1e-9.

## How an instance is solved

`run.jl` stops as soon as the bounds meet:

1. Two heuristics give a first solution.
2. The root LP, rounded up, gives a lower bound.
3. Vertigo's restricted master heuristic solves an integer program over the columns. With
   `--branch`, this step is a branch-and-price: see [Branching](#branching-experimental).

Every solution goes through `tools/check_solution.jl`, which does not use Vertigo.

| File | What it does | Reference |
|---|---|---|
| `pricers/knapsack_dp.jl` | Prices a bin by dynamic programming, with several disjoint columns per call | Martello and Toth 1990 |
| `pricers/knapsack_pairs.jl` | The same with costs on pairs of items, for branching | Kellerer, Pferschy and Pisinger 2004, ch. 11 |
| `branching/pair_model.jl` | The model with pairs of items | Ryan and Foster 1981 |
| `tools/heuristics.jl` | Best-fit decreasing, and bins filled one by one as full as possible | Gupta and Ho 1999 |

There are no cuts. Vertigo's `KnapsackPricer` does not apply here: it rejects the knapsack
row, where `y` has a negative weight.

## Setup

Julia 1.11 or later, and a checkout of Vertigo.jl next to this one, in `../Vertigo`.

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate()'
./tools/fetch_instances.sh             # needs curl, sha256sum and bsdtar (libarchive-tools)
julia --project=. test/runtests.jl     # works without the BPPLIB instances
```

```sh
julia --project=. run.jl instances/bpplib/falkenauer_t/Falkenauer_t60_01.txt --branch
julia --project=. tools/reference.jl instances/example.txt      # enumeration, without Vertigo
```

## Instances and best known solutions

| Set | Instances | Items | Capacity |
|---|---|---|---|
| Falkenauer U | 80 | 120–1000 | 150 |
| Falkenauer T | 80 | 60–501 | 1000 |
| Scholl 1 / 2 / 3 | 720 / 480 / 10 | 50–500 | 100–150 / 1000 / 100000 |
| Wäscher | 17 | 57–239 | 10000 |
| Schwerin 1 / 2 | 100 / 100 | 100 / 120 | 1000 |
| Hard28 | 28 | 160–200 | 1000 |
| AI | 250 | 202–1003 | 1860–78080 |
| ANI | 250 | 201–1002 | 1860–78080 |

- **Licence.** BPPLIB is CC BY-NC-ND 4.0: the instances are downloaded from a pinned commit
  and checked by sha256, not copied here.
- **Best known solutions.** `instances/bks.csv` comes from the workbook `Solutions.xlsx` of
  BPPLIB (`tools/make_bks.py`). All 2115 values are proved optimal there.
- **Convention.** The objective is the number of bins and all data are integers, so there is
  no rounding to agree on. The 499 solutions of AI and ANI in `Results_SSBCP.rar` of BPPLIB
  were run through `tools/check_solution.jl`: all are feasible, with the number of bins in
  `bks.csv`.
- **IRUP.** An instance has the integer round-up property when its optimum is the root LP
  value rounded up. The ANI instances are built not to have it: the root cannot close them.

## Results

```sh
julia --project=. tools/bench.jl --set quick                     # 10 instances
julia --project=. tools/bench.jl --set full --time-limit 600
julia --project=. tools/bench.jl --set full --time-limit 600 --branching yes
```

| Set | Instances | IRUP | Closed at the root | Closed after branching | Mean time |
|---|---|---|---|---|---|
| All | pending full bench | | | | |

**Gain of the DP over the pricing MIP:** pending full bench. Compare `--pricer mip` with the
default `--pricer dp`, on `--set falkenauer_u` for instance.

Published results, for context. The machines, the LP solvers and the methods differ, and the
time limit was one hour: this is not a speed comparison.

| Set | Instances | Belov: solved, mean time | da Silva and Schouery: solved, mean time |
|---|---|---|---|
| Falkenauer U | 80 | 80, < 0.1 s | 80, 0.01 s |
| Falkenauer T | 80 | 80, 56.9 s | 80, 0.1 s |
| Scholl | 1210 | 1210, 0.2 s | 1210, 0.05 s |
| Wäscher | 17 | 17, 0.1 s | 17, 0.3 s |
| Schwerin | 200 | 200, 1.1 s | 200, 0.02 s |
| Hard28 | 28 | 28, 7.5 s | 28, 6.4 s |
| AI, 202 items | 50 | 50, 90.6 s | 50, 0.4 s |
| ANI, 201 items | 50 | 50, 144.2 s | 50, 0.4 s |
| ANI, 402 items | 50 | 1, 3555.6 s | 50, 2.2 s |

Source: R. da Silva and R. Schouery,
[arXiv:2308.03595v3](https://arxiv.org/html/2308.03595v3), Table 1, read on 2026-12-20. Both
algorithms are listed by BPPLIB.

## Branching (experimental)

In the model above, the sum of `x[k, i]` over the bins is 1 as soon as no item is covered
twice, even when the columns are fractional: branching on it achieves nothing. Ryan and Foster
branch on a pair of items, either in the same bin or not. The pair model adds
`t[k, p] = x[k, i] x[k, j]` for every pair `p = (i, j)` that fits in a bin. Its sum over the
bins is 0 or 1 in an integer solution, so Vertigo's ordinary branching on that variable is the
Ryan-Foster branching.

The price is one more variable per pair in the subproblem (above 50000 pairs the demo does not
branch), and a knapsack with costs on the pairs branched on. The pricer enumerates the subsets
of the items linked by these pairs. Deep in the tree they form one large group, and a MIP has
to take over.

What short runs show (see `AGENT_REPORT.md`; the full bench is pending):

- It works on small trees. `Hard28_BPP119` is not IRUP: its root LP is 76, and 77 bins are
  proved optimal in 13 nodes. `Falkenauer_t60_01` closes in 3 nodes and `Falkenauer_t120_00`
  in about 1000, by finding the solution that the restricted master heuristic misses.
- It does not close the four ANI instances tried, in 45 s and 600 to 1000 nodes each: the bound
  stays at 65 for an optimum of 66. Separating one pair at a time moves the LP value too little.
- On Schwerin and Wäscher, items are light, the groups of linked items grow fast, and the
  fallback MIP slows the search down to about two nodes per second.

## Known limits

| What | Why | Tracked in |
|---|---|---|
| No useful branching on the showcase model | The aggregated `x` is integral while the columns are not. Vertigo reports it (`BRANCHING_INCOMPLETE`) but has no rule for it | Vertigo.jl#19, `ISSUES_DRAFT.md` |
| The pricer is set after the workspace is built | With the pricer set first, an initial solution throws a `MethodError`. In this order the solution is checked against the model, then the pricer replaces it | Vertigo.jl#182 |
| Reading a solution uses Vertigo internals | There is no public access to the columns of an integer solution of identical subproblems | Vertigo.jl#155 |
| No non-robust cuts | Vertigo has robust cuts only, on the original variables | Vertigo.jl#108 |
| A run cut by the time limit at its root gives no bound from Vertigo | Vertigo can report a wrong bound, or `OPTIMAL`, when the limit falls in Phase 0 or 1 of column generation. Only the area bound Σw / C is kept. The bug was never seen with a bin cost of 1; the tests trigger it with a cost of 20001 | Vertigo.jl#227 |
| The time limit can be exceeded | For the same reason, `tools/complete_runs.jl` lets the limit stop the search only between two nodes after the root. A run ends late by up to one node (90 s instead of 60 s on HARD0) | Vertigo.jl#227 |

## Credits

M. Delorme, M. Iori and S. Martello. BPPLIB: A library for bin packing and cutting stock
problems. *Optimization Letters*, 12(2):235–250, 2018. The README of BPPLIB gives the origin
of each set.

## License

MIT, see [LICENSE](LICENSE).

The BPPLIB instances are downloaded, not covered, and stay under CC BY-NC-ND 4.0.
