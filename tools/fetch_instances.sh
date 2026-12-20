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
