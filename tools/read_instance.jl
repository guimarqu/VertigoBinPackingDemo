# Reader for the BPP format of BPPLIB: the number of items, the capacity of a bin, then one
# weight per line. Needs `BinPackingInstance` from model.jl.

"""
    read_instance(path) -> BinPackingInstance

Read an instance in the BPP format of BPPLIB. Throws an `ArgumentError` when the number of
weights is not the one announced.
"""
function read_instance(path)
    numbers = parse.(Int, split(read(path, String)))
    n, C = numbers[1], numbers[2]
    w = numbers[3:end]
    length(w) == n || throw(ArgumentError("$path announces $n items and holds $(length(w))"))
    return BinPackingInstance(first(splitext(basename(path))), C, w)
end

"""
    keep_items(inst, nb_items) -> BinPackingInstance

Keep `nb_items` items spread evenly over the instance. The weights are sorted in the files of
BPPLIB, so the first ones would all be large.
"""
function keep_items(inst, nb_items)
    kept = round.(Int, range(1, length(inst.w); length = nb_items))
    return BinPackingInstance(inst.name, inst.C, inst.w[kept])
end
