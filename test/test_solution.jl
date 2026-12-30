@testset "README example, solved" begin
    result = solve(EXAMPLE)
    @test result.lp ≈ 3.5 atol = 1e-9
    @test lower_bound(result) == 4
    @test check_solution(EXAMPLE, result.bins) == 4
    @test is_closed(result)
end

@testset "checker rejects wrong solutions" begin
    good = [[1, 4], [2, 5], [3, 6], [7, 8]]
    @test check_solution(EXAMPLE, good) == 4
    @test_throws ArgumentError check_solution(EXAMPLE, good[1:3])                  # items missing
    @test_throws ArgumentError check_solution(EXAMPLE, [good; [[1]]])              # item twice
    @test_throws ArgumentError check_solution(EXAMPLE, [[1, 2], [4, 5], [3, 6], [7, 8]])  # 12 > 10
    @test_throws ArgumentError check_solution(EXAMPLE, [good; [Int[]]])            # empty bin
    @test_throws ArgumentError check_solution(EXAMPLE, [good; [[9]]])              # unknown item
end

@testset "random instances against the reference" begin
    rng = Xoshiro(2)
    for _ in 1:15
        C = rand(rng, 10:60)
        inst = BinPackingInstance("random", C, rand(rng, 2:C, 10))
        lp, ip, _ = reference(inst)
        result = solve(inst)
        @test check_solution(inst, best_fit_decreasing(inst)) >= ip
        @test result.lp ≈ lp atol = 1e-6
        @test lower_bound(result) <= ip + 1e-6
        @test check_solution(inst, result.bins) >= ip - 1e-6
        if is_closed(result)
            @test length(result.bins) ≈ ip atol = 1e-6
        end
    end
end

# The heuristics solve most small instances: start the search from one bin per item, so that
# it has to find the solution and prove it.
@testset "branching on pairs against the reference" begin
    rng = Xoshiro(5)
    nb_branched = 0
    for _ in 1:40
        C = rand(rng, 20:60)
        inst = BinPackingInstance("random", C, rand(rng, (C ÷ 5):(C ÷ 2), 10))
        _, ip, _ = reference(inst)
        output, bins = search_pair_model(inst, [[i] for i in eachindex(inst.w)], 60.0)
        @test output.status == Vertigo.BranchCutPrice.OPTIMAL
        @test output.best_dual_bound ≈ ip atol = 1e-6
        @test check_solution(inst, bins) ≈ ip atol = 1e-6
        nb_branched += output.nodes_explored > 1
    end
    @info "instances that needed branching: $nb_branched of 40"
end
