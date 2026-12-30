# A tiny instance, solved by branch-and-price: 8 items, and bins of capacity 10.
#
#   julia --project=. example.jl

include("run.jl")

function example()
    weights = [6, 6, 5, 4, 4, 4, 3, 2]
    result = solve(BinPackingInstance("example", 10, weights))

    println("Bins needed: ", length(result.bins))
    for (b, items) in enumerate(result.bins)
        println("Bin ", b, " holds items ", join(sort(items), ", "), ", weight ", sum(weights[items]))
    end
    println("Fewer than ", lower_bound(result), " bins is impossible.")
    return nothing
end

example()
