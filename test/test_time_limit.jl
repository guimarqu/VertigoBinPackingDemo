# A time limit inside column generation must not give a wrong bound or status. Where a limit
# falls depends on the machine: try many.
const SHORT_LIMITS = [0.0; exp10.(range(-4, 0.3; length = 25))]

# `nb_bins` bins cut into three items each, without loss: the optimum is `nb_bins`.
function triplets(rng, nb_bins, C)
    w = Int[]
    for _ in 1:nb_bins
        a = rand(rng, (C ÷ 4):(C ÷ 2 - 1))
        b = rand(rng, (C ÷ 4):(C ÷ 2 - 1))
        append!(w, (a, b, C - a - b))
    end
    return BinPackingInstance("triplets", C, w)
end

@testset "no false proof with a short time limit" begin
    rng = Xoshiro(6)
    cases = [(EXAMPLE, 4), (triplets(rng, 20, 1000), 20), (triplets(rng, 40, 1000), 40)]
    nb_cut = 0
    for (inst, optimum) in cases, time_limit in SHORT_LIMITS
        for branching in (false, true)
            result = solve(inst; branching, time_limit)
            @test lower_bound(result) <= optimum
            @test check_solution(inst, result.bins) >= optimum
            @test !is_closed(result) || length(result.bins) == optimum
            nb_cut += isnothing(result.lp)
        end
        # From one bin per item, the search has no good solution to prune with.
        if time_limit > 0
            output, _ = search_pair_model(inst, [[i] for i in eachindex(inst.w)], time_limit)
            @test output.best_dual_bound <= optimum + BOUND_TOL
            nb_cut += output.status == Vertigo.TIME_LIMIT
        end
    end
    # Otherwise the limits were not short enough to test anything.
    @test nb_cut > 0
    @info "runs cut by the time limit: $nb_cut"
end

# With a bin cost above the cost of an artificial variable (10000), column generation needs its
# Phase 1, where a cut was once read wrongly (Vertigo.jl#227).
const BIN_COST = 20_001.0
const LIMIT = 0.2

# `price`, but its k-th call ends after the time limit.
function late_pricer(price, k)
    nb_calls = 0
    return function (query)
        nb_calls += 1
        if nb_calls == k
            sleep(LIMIT + 0.05)
        end
        return price(query)
    end
end

function costly_root(inst, k)
    model = build_model(inst; K = identical_bins(length(inst.w)))
    @objective(model, Min, BIN_COST * sum(model[:y]))
    set_highs!(model)
    decomposition = decompose(model)
    set_pricer!(late_pricer(bin_pricer(inst), k), decomposition, bin_variables(model))
    return decomposition
end

function costly_search(inst, k)
    pairs = compatible_pairs(inst)
    model = build_pair_model(inst, pairs)
    @objective(model, Min, BIN_COST * sum(model[:y]))
    set_highs!(model)
    decomposition = decompose_pair_model(model)
    block = only(only(axes(model[:y])))
    variables = [bin_variables(model); [model[:t][block, p] for p in eachindex(pairs)]]
    pricer = late_pricer(pair_pricer(inst, pairs; max_columns = 20), k)
    return _search(decomposition, variables, pricer, [[i] for i in eachindex(inst.w)], LIMIT;
        pairs, rmp_heuristic = false)
end

@testset "no false proof when Phase 1 is cut" begin
    costly_root(EXAMPLE, 1), costly_search(EXAMPLE, 1)    # compile before the clock matters
    for k in 1:25
        root = solve_root(costly_root(EXAMPLE, k); time_limit = LIMIT)
        @test root.status != master_infeasible
        @test root.status != optimal || root.master_lp_obj ≈ 3.5 * BIN_COST
        @test something(root.incumbent_dual_bound, -Inf) <= 3.5 * BIN_COST + 1
    end

    # An instance that branches, cut at its root or in a later node. Its optimum is 4 bins.
    inst = BinPackingInstance("branches", 31, [10, 6, 15, 6, 8, 10, 7, 15, 11, 9, 11, 8])
    for k in 1:40
        output, bins = costly_search(inst, k)
        @test output.best_dual_bound <= 4 * BIN_COST + 1
        @test check_solution(inst, bins) >= 4
        is_optimal = output.status == Vertigo.BranchCutPrice.OPTIMAL
        @test !is_optimal || length(bins) == 4
    end
end
