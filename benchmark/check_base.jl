# Do the model and the published values speak of the same problem? The published solution of
# at least one instance per set, put into the model, must be feasible and cost what is published.
# Nothing is solved. Needs benchmark/fetch_instances.sh first.
#
#   julia --project=benchmark/reference benchmark/check_base.jl

include("reference/load_instance.jl")

function read_published()
    rows = [split(line, ",") for line in Iterators.drop(eachline(joinpath(@__DIR__, "bks.csv")), 1)]
    return Dict(row[1] => (set = row[2], value = parse(Float64, row[3])) for row in rows)
end

"""
    check_instance(name, value) -> Bool

Whether the published solution of an instance confirms its published `value`. VPSolver did not
always reach the optimum: a feasible solution with more bins confirms nothing. Throws an error
if the solution breaks the model, or beats the optimum.
"""
function check_instance(name, value)
    model = build_model(joinpath(@__DIR__, "instances", "$name.json"))
    bins = JSON.parsefile(joinpath(@__DIR__, "solutions", "$name.json"))
    point = Dict(variable => 0.0 for variable in all_variables(model))
    for (k, items) in enumerate(bins)
        point[model[:y][k]] = 1.0
        for i in items
            point[model[:x][k, i]] = 1.0
        end
    end
    violations = primal_feasibility_report(model, point)
    if !isempty(violations)
        error("$name: the published solution violates $(length(violations)) constraints")
    end
    cost = JuMP.value(variable -> point[variable], objective_function(model))
    if cost < value
        error("$name: the published solution costs $cost in the model, below $value")
    end
    println(name, ": ", Int(cost), " bins, ", cost == value ? "as published" : "not optimal")
    return cost == value
end

function main()
    published = read_published()
    names = [first(splitext(file)) for file in readdir(joinpath(@__DIR__, "solutions"))]
    confirmed = filter(name -> check_instance(name, published[name].value), names)
    unchecked = setdiff(
        (row.set for row in values(published)), (published[name].set for name in confirmed))
    if !isempty(unchecked)
        error("no published solution to check the sets: $(join(unchecked, ", "))")
    end
    return nothing
end

main()
