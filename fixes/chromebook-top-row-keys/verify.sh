#!/bin/bash
# 0 = every top-row problem is fixed and this fix did it, 3 = all fixed, but
# by something else, 1 = something is still wrong
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

pm=$(physmap) || exit 1
lock_key_remapped || exit 1
[ -z "$(missing_bindings "$pm")" ] || exit 1
if grep -qsF "$MARKER" "$HWDB" || [ -s "$STATE" ]; then
    echo "the lock key locks the screen, and the top row's fullscreen and overview keys work"
    exit 0
fi
echo "the top row already works, but not because of this fix"
exit 3
