# The instances of BPPLIB are not redistributed: run tools/fetch_instances.sh to test on them.
const FALKENAUER = joinpath(ROOT, "instances", "bpplib", "falkenauer_u", "Falkenauer_u120_00.txt")

@testset "README example" begin
    lp, ip, _ = reference(EXAMPLE)
    @test lp ≈ 3.5 atol = 1e-9
    @test ip ≈ 4 atol = 1e-9
end

# Root LP values measured on the demo before its restructuring (commit 466b48e).
@testset "root LP of the three formulations" begin
    cases = [(EXAMPLE, 8, 3.5)]
    if isfile(FALKENAUER)
        u120 = read_instance(FALKENAUER)
        push!(cases, (keep_items(u120, 14), 14, 5.6))
        push!(cases, (keep_items(u120, 18), 18, 7.151515151515151))
    else
        @info "BPPLIB instances not fetched: testing on the example only"
    end
    for (inst, nb_bins, expected) in cases, (label, decomposition) in formulations(inst, nb_bins)
        @testset "$label, $(length(inst.w)) items" begin
            output = solve_root(decomposition())
            @test output.status == optimal
            @test output.master_lp_obj ≈ expected atol = 1e-9
        end
    end
end

@testset "too few bins" begin
    for (label, decomposition) in formulations(EXAMPLE, 3)
        @testset "$label" begin
            @test solve_root(decomposition()).status == master_infeasible
        end
    end
end
