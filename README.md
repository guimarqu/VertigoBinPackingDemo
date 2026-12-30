# Vertigo bin packing demo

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

## Instances and BKS

- **Instances**: the 2115 instances of [BPPLIB](https://github.com/mdelorme2/BPPLIB) (Falkenauer, Scholl,
  Wäscher, Schwerin, Hard28, AI and ANI), under CC BY-NC-ND 4.0. They are downloaded, not copied here.
- **BKS**: the workbook
  [`Solutions.xlsx`](https://github.com/mdelorme2/BPPLIB/blob/fc3aa784a3b14282fc591d710f056abc1b1451c3/Instances/Solutions/Solutions.xlsx)
  of BPPLIB. All the values are proved optimal.

The values are in [`benchmark/bks.csv`](benchmark/bks.csv), each with its source.
