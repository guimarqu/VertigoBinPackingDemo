# The only link between the benchmark and the model: a JSON file in, the unsolved model out.

import JSON

include("model.jl")

function build_model(instance_path::String)
    data = JSON.parsefile(instance_path)
    inst = BinPackingInstance(data["name"], data["C"], Int.(data["w"]))
    # One bin per item would make the model far too large. `nb_bins` is the size of the solution
    # of best-fit decreasing (see convert_instances.jl), so an optimal solution needs no more.
    return build_model(inst; K = 1:data["nb_bins"])
end
