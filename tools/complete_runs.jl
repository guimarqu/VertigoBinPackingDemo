# Copied from VertigoRosteringDemo, tools/complete_runs.jl, commit
# 24ddca9a1607b6dcd7037724d37e4fde31a21226. The Vertigo bug is Vertigo.jl#227.
#
# Guard against wrong bounds. When the time limit falls inside a column generation run, Vertigo
# can call the node infeasible, drop it, and report a bound, or OPTIMAL, that is not proved.
#
# So the time limit may only stop the search between two nodes. Vertigo sets the deadline of
# column generation when the search starts, and this strategy removes it once the root is
# evaluated. The root itself can still be cut: `is_root_complete` tells, and without it nothing
# is proved. The price is a run that ends late, by one node and its strong branching probes.

struct CompleteRuns{R} <: Vertigo.Branching.AbstractBranchingStrategy
    rule::R                             # chooses the branching variable
    is_root_complete::Base.RefValue{Bool}
end

CompleteRuns(rule) = CompleteRuns(rule, Ref(false))

# Vertigo calls it right after the column generation of each node, before it reads the result.
function Vertigo.Branching.on_node_evaluated(strategy::CompleteRuns, space, node, cg_output)
    if time() < space.deadline
        # Only the root runs with a deadline, so the first node decides.
        strategy.is_root_complete[] |= space.nodes_explored == 1
        Vertigo.ColGen.set_deadline!(space.ws, Inf)
    end
    return Vertigo.Branching.on_node_evaluated(strategy.rule, space, node, cg_output)
end

function Vertigo.Branching.select_branching_variable(
    strategy::CompleteRuns, space, node, primal_values::Dict{MOI.VariableIndex,Float64}
)
    return Vertigo.Branching.select_branching_variable(strategy.rule, space, node, primal_values)
end
