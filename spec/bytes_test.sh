#!/usr/bin/env bash
# The boot stub that is proved is the one that is built.
set -euo pipefail

if ! diff <("$1" "$2") "$3"; then
    echo "boot.S has changed. Write its bytes anew, and mend the proof if it needs it:" >&2
    echo "    bazel build //:boot && spec/bytes.sh bazel-bin/boot.bin > spec/src/Stub/Bytes.antt" >&2
    exit 1
fi
