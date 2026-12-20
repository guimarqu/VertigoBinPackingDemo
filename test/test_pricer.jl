using Random

# The best reduced cost of a bin, by a HiGHS MIP.
function mip_pricing_value(inst, costs)
    n = length(inst.w)
    model = Model(HiGHS.Optimizer)
    set_silent(model)
    @variable(model, x[1:n], Bin)
    @variable(model, y, Bin)
    @constraint(model, sum(inst.w[i] * x[i] for i in 1:n) <= inst.C * y)
    @objective(model, Min, sum(costs[i] * x[i] for i in 1:n) + costs[n + 1] * y)
    optimize!(model)
    @assert is_solved_and_feasible(model)
    return objective_value(model)
end

is_bin(inst, column) = column[end] == 1 && sum(inst.w .* column[1:(end - 1)]) <= inst.C

@testset "pricer against a MIP on random costs" begin
    rng = Xoshiro(1)
    for _ in 1:40
        n, C = rand(rng, 5:40), rand(rng, 20:200)
        # Few distinct weights, so that the items of one weight compete.
        inst = BinPackingInstance("random", C, rand(rng, 1:rand(rng, 5:C), n))
        costs = [randn(rng, n) .- 0.5; 1.0 + randn(rng)]
        answer = bin_pricer(inst; max_columns = n)(OracleQuery(costs, MOI.MIN_SENSE))
        @test answer.bound ≈ mip_pricing_value(inst, costs) atol = 1e-6
        @test min(0.0, sum(costs .* first(answer.solutions))) ≈ answer.bound atol = 1e-9
        @test all(column -> is_bin(inst, column), answer.solutions)
        # The columns share no item.
        @test all(<=(1), sum(column[1:n] for column in answer.solutions))
    end
end

@testset "pricer edge cases" begin
    inst = BinPackingInstance("edge", 10, [10, 4, 4, 4, 11])
    price(costs) = bin_pricer(inst; max_columns = 5)(OracleQuery(costs, MOI.MIN_SENSE))
    # No profitable item: the empty bin gives the bound 0.
    @test price([1.0, 1.0, 1.0, 1.0, 1.0, 1.0]).bound == 0.0
    # An item heavier than the bin is never packed, whatever its profit.
    @test price([0.0, 0.0, 0.0, 0.0, -100.0, 1.0]).bound == 0.0
    # Three items of weight 4, of which only the two best fit together.
    @test price([0.0, -1.0, -3.0, -2.0, 0.0, 1.0]).bound ≈ -4.0
end
