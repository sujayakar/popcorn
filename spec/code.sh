#!/usr/bin/env bash
# Writes the machine code of the boot stub, but for the tables of pages, as src/Stub/Code.antt.
set -euo pipefail

cat <<'HEAD'
-- The machine code of `boot.S`, but for the tables of pages, 256 bytes at a time. ../../code.sh wrote this,
-- and `bazel test //spec:bytes_test` compares it. A number is a block's place in the file.

from Prim.Native.Nat use ℕ
from std.List use List, [], ◌∷◌
HEAD
for block in {0..15} {64..95}; do
    echo
    echo "unfoldable pub block$block : List ℕ"
    echo "block$block ="
    if ! od -An -v -tu1 -j $((block * 256)) -N 256 "$1" | grep -q '[1-9]'; then
        echo '    [] -- Zeros'
        continue
    fi
    od -An -v -tu1 -w16 -j $((block * 256)) -N 256 "$1" |
        sed -E 's/^ +//; s/ +/, /g; s/^/    /; s/$/,/; 1s/^   /    [/; $s/,$/ ]/'
done
cat <<'TAIL'

-- The first page's, but for the last block, which has the code that starts another processor
unfoldable pub blocks : List (List ℕ)
blocks = [ block0, block1, block2, block3, block4, block5, block6, block7, block8, block9, block10,
    block11, block12, block13, block14 ]

-- Those of the second page of code and of the page after it, which has the doors. The last one ends with words
-- that aren't code.
unfoldable pub more_blocks : List (List ℕ)
more_blocks = [ block64, block65, block66, block67, block68, block69, block70, block71, block72,
    block73, block74, block75, block76, block77, block78, block79, block80, block81, block82,
    block83, block84, block85, block86, block87, block88, block89, block90, block91, block92,
    block93, block94, block95 ]
TAIL
