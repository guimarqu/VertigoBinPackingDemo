#!/bin/sh
# Download the instances of BPPLIB into instances/bpplib/<set>/.
# BPPLIB is CC BY-NC-ND 4.0, so the files are fetched, not redistributed here.
# The commit is pinned and every archive is checked against its sha256.
set -eu

BPPLIB_COMMIT=fc3aa784a3b14282fc591d710f056abc1b1451c3
URL="https://raw.githubusercontent.com/mdelorme2/BPPLIB/$BPPLIB_COMMIT/Instances/Benchmarks"

cd "$(dirname "$0")/.."
DEST=instances/bpplib
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# fetch ARCHIVE SHA256: download an archive and check it
fetch() {
    curl -fsSL -o "$TMP/archive.rar" "$URL/$1"
    echo "$2  $TMP/archive.rar" | sha256sum -c --quiet -
    rm -rf "$TMP/files"
    mkdir "$TMP/files"
    LC_ALL=C.UTF-8 bsdtar -xf "$TMP/archive.rar" -C "$TMP/files"
}

# keep SET PATTERN: move the instances whose file name matches PATTERN to the set's folder
keep() {
    mkdir -p "$DEST/$1"
    find "$TMP/files" -type f -name "$2" -exec mv {} "$DEST/$1/" \;
    echo "$1: $(ls "$DEST/$1" | wc -l) instances"
}

fetch 1_Falkenauer.rar e09f6ed02addc00f21db98229c17e1bdc0e42d201a3a799598594057a5a85316
keep falkenauer_u 'Falkenauer_u*.txt'
keep falkenauer_t 'Falkenauer_t*.txt'

fetch 2_Scholl.rar b1b0dd2c4f641256a5a5638fc5a5eb0819ac3f2da9baf1be0cad87176e5d1971
keep scholl_1 'N?C?W?_?.txt'
keep scholl_2 'N?W?B?R?.txt'
keep scholl_3 'HARD?.txt'

fetch 3_W%C3%A4scher.rar 61c703fb5a76fa3f74e4be5baad60a1ace57a11a73833843fba33f9575cfeb88
keep waescher 'Waescher_*.txt'

fetch 4_Schwerin.rar 3c7d0a5d291cf842669cbca5d0b5249e6c0ec22476c4e0c9d9dace35571b7d59
keep schwerin_1 'Schwerin1_*.txt'
keep schwerin_2 'Schwerin2_*.txt'

fetch 5_Hard28.rar cee6c3417a5fd34d69da1142898e70720f32a4b37c2e555e9cc07aae83104fec
keep hard28 'Hard28_*.txt'

fetch 7_ANI_AI.rar 049d4b37b3f67ad9a195879ec2a3f5589270ad84f33a5ed54d3da6e918e76c42
keep ai '*_DI_*.txt'
keep ani '*_NR_*.txt'
