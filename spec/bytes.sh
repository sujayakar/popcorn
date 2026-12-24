#!/usr/bin/env bash
# Writes the boot stub, a file of six pages, as src/Stub/Bytes.antt.
set -euo pipefail

cat <<'HEAD'
-- `boot0.bin`, by pages. ../../bytes.sh wrote this, and `bazel test //spec:bytes_test` compares it with
-- the file that klink puts in the image.

from Prim.Native.Nat use ℕ
from std.List use List, [], ◌∷◌
HEAD
for page in 0 1 2 3 4 5; do
    echo
    echo "unfoldable pub page$page : List ℕ"
    echo "page$page ="
    od -An -v -tu1 -w16 -j $((page * 4096)) -N 4096 "$1" |
        sed -E 's/^ +//; s/ +/, /g; s/^/    /; s/$/,/; 1s/^   /    [/; $s/,$/ ]/'
done
