# The decomposition of model.jl written directly with `DWReformulationBuilder`: a reference for
# what the DML compiles the compact model to. Needs `BinPackingInstance` from model.jl.
using JuMP
using HiGHS
using Vertigo
using Vertigo: DWReformulation, DWReformulationBuilder, PricingSubproblemId, TaggedCI,
    add_coupling_coefficient!, add_coupling_constraint!, add_sp_variable!, add_subproblem!,
    build, set_models!

"""
    hand_built_decomposition(inst, nb_bins) -> DWReformulation

One subproblem, a knapsack over the items. It has no setup variable: the cost of a bin is the
fixed cost of the subproblem.
"""
function hand_built_decomposition(inst, nb_bins)
    items = eachindex(inst.w)
    master = Model(HiGHS.Optimizer)
    set_silent(master)
    set_attribute(master, "threads", 1)
    @constraint(master, cover[i in items], 0 >= 1)
    @constraint(master, convexity_ub, 0 <= nb_bins)
    @objective(master, Min, 0)

    sp = Model(HiGHS.Optimizer)
    set_silent(sp)
    set_attribute(sp, "threads", 1)
    @variable(sp, z[i in items], Bin)
    @constraint(sp, sum(inst.w[i] * z[i] for i in items) <= inst.C)
    @objective(sp, Min, 0)

    sp_id = PricingSubproblemId(1)
    builder = DWReformulationBuilder{Tuple{Int,Int}}(minimize = true)
    add_subproblem!(builder, sp_id, 1.0, 0.0, Float64(nb_bins))
    for i in items
        add_sp_variable!(builder, sp_id, index(z[i]), 0.0)
        add_coupling_coefficient!(builder, sp_id, index(z[i]), index(cover[i]), 1.0)
        add_coupling_constraint!(builder, index(cover[i]), 1.0)
    end
    decomposition = build(builder)
    set_models!(
        decomposition, backend(master),
        Dict{PricingSubproblemId,Any}(sp_id => backend(sp)),
        Dict{PricingSubproblemId,TaggedCI}(sp_id => TaggedCI(index(convexity_ub))),
        Dict{PricingSubproblemId,TaggedCI}()
    )
    return decomposition
end
