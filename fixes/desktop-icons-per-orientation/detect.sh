#!/bin/bash
# 1 = not applicable or already done, 4 = available, 0 = our copy is out of
# date, 2 = DING is a version this cannot patch
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

can_rotate || exit 1
d=$(ding_dir) || exit 1
current "$d" && exit 1
if patched "$d"; then
    echo "the installed per-orientation code is out of date"
    exit 0
fi
why=$(python3 -I "$FIX_DIR/patch.py" "$d/app/fileItem.js" 2>&1) || { echo "$why"; exit 2; }
echo "desktop icons have one position for both orientations: moving one in portrait loses its landscape spot"
exit 4
