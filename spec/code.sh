#!/usr/bin/env bash
# Writes the machine code of the boot stub, up to the tables of pages, as src/Stub/Code.antt.
set -euo pipefail

cat <<'HEAD'
-- The machine code of `boot.S`, up to the tables of pages, 256 bytes at a time. ../../code.sh wrote this, and
-- `bazel test //spec:bytes_test` compares it.

from Prim.Native.Nat use ℕ
from std.List use List, [], ◌∷◌
HEAD
for block in {0..15}; do
    echo
    echo "unfoldable pub block$block : List ℕ"
    echo "block$block ="
    od -An -v -tu1 -w16 -j $((block * 256)) -N 256 "$1" |
        sed -E 's/^ +//; s/ +/, /g; s/^/    /; s/$/,/; 1s/^   /    [/; $s/,$/ ]/'
done
cat <<'TAIL'

-- All but the last block, which has the code that starts a second processor
unfoldable pub blocks : List (List ℕ)
blocks = [ block0, block1, block2, block3, block4, block5, block6, block7, block8, block9, block10,
    block11, block12, block13, block14 ]
TAIL
