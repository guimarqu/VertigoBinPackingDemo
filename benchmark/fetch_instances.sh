#!/bin/sh
# Download BPPLIB, and write instances of it as JSON in benchmark/instances/. BPPLIB is
# CC BY-NC-ND 4.0: nothing that comes from it is committed.
#
# usage: benchmark/fetch_instances.sh [NAME...]
#   NAME is an instance or a set of bks.csv, e.g. hard28. Default: 16 instances, from every set.
# Needs curl, sha256sum, bsdtar (libarchive-tools) and julia.
set -eu
cd "$(dirname "$0")/.."

if [ ! -d instances/bpplib ]; then
    ./tools/fetch_instances.sh
fi

# The solutions of VPSolver that BPPLIB publishes, for check_base.jl.
SOLUTIONS=instances/bpplib_solutions
if [ ! -d "$SOLUTIONS" ]; then
    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT
    curl -fsSL -o "$TMP/solutions.rar" "https://raw.githubusercontent.com/mdelorme2/BPPLIB/fc3aa784a3b14282fc591d710f056abc1b1451c3/Instances/Solutions/Results_VPS.rar"
    echo "42ae58f4e4ea8baa83cd57e5902e4828b7bc4281bf93961febd70653e064021d  $TMP/solutions.rar" |
        sha256sum -c --quiet -
    LC_ALL=C.UTF-8 bsdtar -xf "$TMP/solutions.rar" -C "$TMP"
    mv "$TMP/Results_VPS" "$SOLUTIONS"
fi

julia --project=. benchmark/convert_instances.jl "$@"
