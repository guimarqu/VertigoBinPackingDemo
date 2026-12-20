@testset "pair pricer against enumeration" begin
    rng = Xoshiro(4)
    for _ in 1:200
        n, C = rand(rng, 3:10), rand(rng, 10:40)
        dp = KnapsackDP(rand(rng, 2:C, n), C)
        profits = randn(rng, n) .+ 0.3
        gains = Dict(minmax(i, j) => 2 * randn(rng)
            for (i, j) in eachcol(rand(rng, 1:n, 2, rand(rng, 0:5))) if i != j)
        is_available = rand(rng, n) .> 0.1

        value(items) = sum(profits[items]; init = 0.0) +
            sum(gain for ((i, j), gain) in gains if i in items && j in items; init = 0.0)
        fits(items) = all(is_available[items]) && sum(dp.w[items]; init = 0) <= C
        subsets = ([i for i in 1:n if isodd(mask >> (i - 1))] for mask in 0:(2^n - 1))
        best = maximum(value(items) for items in subsets if fits(items))

        for solve in (solve_pair_knapsack!, _solve_pair_mip)
            profit, items = solve(dp, profits, gains, is_available)
            @test profit ≈ best atol = 1e-6
            @test value(items) ≈ best atol = 1e-6
            @test allunique(items) && fits(items)
        end
    end
end
