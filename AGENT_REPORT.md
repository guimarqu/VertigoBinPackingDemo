# Agent report, demo 02 (VertigoBinPackingDemo)

Vertigo bf376be, Julia 1.12.2, HiGHS.jl 1.29.1, one thread, pinned on one Cortex-X925 core.
The machine was shared (load average 4 to 10): the times are indicative.

## 1. Status of each step

| Step | Status | Notes |
|---|---|---|
| 0.1 Review | done | `REVIEW.md`, committed before any change |
| 0.2 Restructuring | done | Commit of its own. Patterns and hand-built formulations kept as tests |
| 0.3 Same values before and after | done | Example, 14 and 18 items in the tests (1e-9). The whole of t60_00 and u120_00 compared by hand: 8e-12 and 7e-11 |
| 0.4 Problem and example in the README | done | 8 items, capacity 10, LP 3.5, 4 bins |
| 1 Instances and BKS | done | 11 sets, 2115 instances, sha256 checked |
| 2 DP pricer | done | `KnapsackPricer` tried: it rejects the compact model |
| 3 Root on all sets | partial | The tool is ready. Only the quick set and samples were run, as instructed |
| 4 Primal heuristics | done | BFD, a second constructive heuristic, and `rmp_heuristic` |
| 5 Branching | partial | Exact and tested, closes one non-IRUP instance, does not close ANI in 45 s |
| 6 Bench | done | `--set quick`, `full` or one set. `full` was not run |

Tests: `julia --project=. test/runtests.jl`, 2313 checks, all pass.

## 2. Quick set

Without branching (`--set quick`, about 3 min 40 s):

```
Falkenauer_u120_00     restricted master LP    47.265957  bounds   48   48  BKS   48  nodes    1      1.97 s
Falkenauer_u250_00     restricted master LP    98.553333  bounds   99   99  BKS   99  nodes    1     13.22 s
Falkenauer_u500_00     open              LP   197.580000  bounds  198  200  BKS  198  nodes    1     60.51 s
Falkenauer_u1000_00    root              LP   398.426667  bounds  399  399  BKS  399  nodes    0      1.32 s
Falkenauer_t60_00      restricted master LP    20.000000  bounds   20   20  BKS   20  nodes    1      0.04 s
Falkenauer_t120_00     open              LP    40.000000  bounds   40   41  BKS   40  nodes    1      0.48 s
Falkenauer_t249_00     open              LP    83.000000  bounds   83   84  BKS   83  nodes    1     60.26 s
N1C1W1_A               root              LP    24.750000  bounds   25   25  BKS   25  nodes    0      0.02 s
N2W1B1R0               root              LP    33.333333  bounds   34   34  BKS   34  nodes    0      0.02 s
HARD0                  open              LP    55.006933  bounds   56   57  BKS   56  nodes    1     66.50 s
| Set | Instances | IRUP | Primal = BKS | Closed by the root | by the restricted master | by branching | Open | Mean time (s) | Max time (s) |
|---|---|---|---|---|---|---|---|---|---|
| falkenauer_u | 4 | 4 | 3 | 1 | 2 | 0 | 1 | 19.25 | 60.51 |
| falkenauer_t | 3 | 3 | 1 | 0 | 1 | 0 | 2 | 20.26 | 60.26 |
| scholl_1 | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 0.02 | 0.02 |
| scholl_2 | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 0.02 | 0.02 |
| scholl_3 | 1 | 1 | 0 | 0 | 0 | 0 | 1 | 66.50 | 66.50 |
```

With branching, 60 s per instance (`--set quick --branching yes --time-limit 60`):

```
Falkenauer_u120_00     branching         LP    47.265957  bounds   48   48  BKS   48  nodes    3      2.26 s
Falkenauer_u250_00     branching         LP    98.553333  bounds   99   99  BKS   99  nodes    3      5.16 s
Falkenauer_u500_00     open              LP   197.580000  bounds  198  200  BKS  198  nodes    1     60.14 s
Falkenauer_u1000_00    root              LP   398.426667  bounds  399  399  BKS  399  nodes    0      1.35 s
Falkenauer_t60_00      restricted master LP    20.000000  bounds   20   20  BKS   20  nodes    1      0.13 s
Falkenauer_t120_00     branching         LP    40.000000  bounds   40   40  BKS   40  nodes 1017     43.67 s
Falkenauer_t249_00     open              LP    83.000000  bounds   83   84  BKS   83  nodes  354     65.44 s
N1C1W1_A               root              LP    24.750000  bounds   25   25  BKS   25  nodes    0      0.01 s
N2W1B1R0               root              LP    33.333333  bounds   34   34  BKS   34  nodes    0      0.02 s
HARD0                  open              LP    55.006933  bounds   56   59  BKS   56  nodes  103     89.78 s
| Set | Instances | IRUP | Primal = BKS | Closed by the root | by the restricted master | by branching | Open | Mean time (s) | Max time (s) |
|---|---|---|---|---|---|---|---|---|---|
| falkenauer_u | 4 | 4 | 3 | 1 | 0 | 2 | 1 | 17.23 | 60.14 |
| falkenauer_t | 3 | 3 | 2 | 0 | 1 | 1 | 1 | 36.41 | 65.44 |
| scholl_1 | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 0.01 | 0.01 |
| scholl_2 | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 0.02 | 0.02 |
| scholl_3 | 1 | 1 | 0 | 0 | 0 | 0 | 1 | 89.78 | 89.78 |
```

Root LP, DP against MIP (same decomposition; the DP also returns several columns per call, so
the gain is not due to the pricing time alone):

```
Falkenauer_t60_00    mip=false optimal LP 20.000000000 0.025 s
Falkenauer_t60_00    mip=true  optimal LP 20.000000000 18.325 s
Falkenauer_t60_01    mip=false optimal LP 20.000000000 0.018 s
Falkenauer_t60_01    mip=true  optimal LP 20.000000000 19.799 s
Falkenauer_u120_00   mip=false optimal LP 47.265957447 0.029 s
Falkenauer_u120_00   mip=true  optimal LP 47.265957447 34.507 s
Falkenauer_u120_01   mip=false optimal LP 48.048611111 0.032 s
Falkenauer_u120_01   mip=true  optimal LP 48.048611111 21.516 s
```

Samples with branching, 45 s per instance:

```
Falkenauer_t60_01    root LP 20.00000 root 0.03s bounds 20 20 BKS 20 nodes 3 pairs 1770 search OPTIMAL 1.8s
201_2500_NR_0        root LP 65.00000 root 0.42s bounds 65 66 BKS 66 nodes 1000 pairs 16364 search TIME_LIMIT 46.5s
201_2500_NR_1        root LP 65.00000 root 0.44s bounds 65 66 BKS 66 nodes 625 pairs 16340 search TIME_LIMIT 46.9s
201_2500_NR_2        root LP 65.00000 root 0.42s bounds 65 66 BKS 66 nodes 845 pairs 16364 search TIME_LIMIT 46.6s
201_2500_NR_3        root LP 65.00000 root 0.41s bounds 65 66 BKS 66 nodes 919 pairs 16361 search TIME_LIMIT 46.9s
201_2500_DI_0        root LP 65.00000 root 0.32s bounds 65 66 BKS 65 nodes 592 pairs 16565 search TIME_LIMIT 46.6s
201_2500_DI_1        root LP 65.00000 root 0.43s bounds 65 66 BKS 65 nodes 542 pairs 16544 search TIME_LIMIT 47.0s
201_2500_DI_2        root LP 65.00000 root 0.34s bounds 65 66 BKS 65 nodes 714 pairs 16567 search TIME_LIMIT 46.9s
Hard28_BPP13         root LP 66.99964 root 0.15s bounds 67 68 BKS 67 nodes 1576 pairs 12516 search TIME_LIMIT 46.2s
Hard28_BPP119        root LP 76.00000 root 0.16s bounds 77 77 BKS 77 nodes 13 pairs 15647 search OPTIMAL 2.5s
Hard28_BPP14         root LP 60.99796 root 0.10s bounds 61 62 BKS 62 nodes 3297 pairs 9823 search TIME_LIMIT 45.9s
Schwerin1_BPP1       root LP 17.53818 root 0.04s bounds 18 19 BKS 18 nodes 80 pairs 4950 search TIME_LIMIT 47.0s
Schwerin1_BPP2       root LP 17.56731 root 0.08s bounds 18 19 BKS 18 nodes 88 pairs 4950 search TIME_LIMIT 46.7s
Schwerin2_BPP1       root LP 21.46731 root 0.10s bounds 22 23 BKS 22 nodes 120 pairs 7140 search TIME_LIMIT 51.6s
Waescher_TEST0005    root LP 27.99417 root 0.46s bounds 28 29 BKS 28 nodes 97 pairs 6441 search TIME_LIMIT 49.4s
Waescher_TEST0014    root LP 22.99965 root 0.14s bounds 23 24 BKS 23 nodes 569 pairs 4560 search TIME_LIMIT 49.6s
```

Before any LP, the better of the two heuristics reaches the BKS on 42 of 80 Falkenauer U, 0 of
80 Falkenauer T, 648 of 720 Scholl 1, 388 of 480 Scholl 2, 0 of 10 Scholl 3, 12 of 17 Wäscher,
7 and 29 of 100 Schwerin 1 and 2, and 5 of 28 Hard28. BFD alone reaches it on all 250 ANI.

## 2b. Guard against wrong results at the time limit (Vertigo.jl#227), added afterwards

- A root cut by the limit proves nothing: no bound from Vertigo, no `OPTIMAL`. The area bound
  Σw / C, which does not come from Vertigo, is kept. After the root, the limit stops the search
  only between two nodes (`tools/complete_runs.jl`, copied from VertigoRosteringDemo 6a2ac0d).
- **Was this demo wrong before?** Not on any run seen. The bug needs a row that costs more to
  cover than an artificial variable (10000), and a bin costs 1. 208 runs of the old code with
  limits from 0 to 2 s, and cuts forced at every pricing call, gave no wrong bound.
- **Does the test reach the bug?** Yes, with a bin cost of 20001: the old code then claims
  OPTIMAL with 12 bins for an optimum of 4. The new code makes no wrong claim.
- **README results that change: none.** The tables above and the samples were run again: same
  root LPs, bounds, bins and instances closed. Only times and node counts of runs stopped by the
  limit move (ANI: "700 to 900 nodes" is now "600 to 1000").
- **Cost:** runs end later. HARD0 with branching takes 90 s for a limit of 60 s (70 s before).

## 3. BKS

2115 instances with a source, 0 without: `Solutions.xlsx` of BPPLIB at commit fc3aa78, all marked
solved. The 499 published solutions of AI and ANI were checked: feasible, with the same value.

## 4. Limits of Vertigo met

- No branching rule on the columns of identical subproblems: #19, draft in `ISSUES_DRAFT.md`.
- #182: avoided by calling `set_pricer!` after the workspace is built.
- #155: the bins of the incumbent are read through `bp_pool` and `mapped_original_var`, internal.
- #108: no non-robust cuts.
- #227: guarded, see 2b.
- #126 and #127 were tried again: fixed. The old README still listed them.
- Branch-and-price has no option to converge the root LP while still rounding bounds to prune.
  The root LP is therefore solved first, alone, and again when a search follows.

## 5. Full bench

```sh
julia --project=. tools/bench.jl --set full --time-limit 600                    # root
julia --project=. tools/bench.jl --set full --time-limit 60 --branching yes     # with branching
```

- **Root: at most about 24 h**, probably much less. Estimate: some 980 instances (all AI and ANI assumed) are left open
  by the heuristics, with up to 60 s of restricted master each (16 h), plus the roots of the
  large AI and ANI (100 s each for 1002 items, solved twice). The 801-item ones were not timed.
- **Branching at 600 s could take up to 164 h**, over the 48 h budget: hence 60 s above, for
  20 h or so. At 60 s the largest AI and ANI do not finish their root. Sets can be run one by
  one: `--set hard28`.
- Since the guard, a run can also pass its limit by one node, which these estimates ignore.
- Runs are sequential and the CSV is written after each instance.

## 6. To check first

1. **The second constructive heuristic** (`fullest_bins`) was not asked for. It is what closes
   Falkenauer_u1000_00 and others at the root, so it changes what
   "closed at the root" measures.
2. **Rounding.** LP values of AI are 1e-6 above an integer, and dual bounds up to 1e-3 below it.
   `BOUND_TOL = 1e-4` in `run.jl` follows Vertigo's own tolerance. The bench stops on any bound
   that contradicts a BKS; none did.
3. **The pair model** covers items with `== 1`, the showcase model with `>= 1`.
4. **The literature table** of the README was read from the HTML version of arXiv:2308.03595v3
   by a web tool, not by eye. Compare it with the paper.
5. The README links to `guimarqu/Vertigo.jl`; some Vertigo documents say `nablarise`.
