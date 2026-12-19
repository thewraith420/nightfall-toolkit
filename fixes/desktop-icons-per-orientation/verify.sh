#!/bin/bash
# 0 = this fix is in the copy of DING that GNOME loads, 1 = it is not
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

d=$(ding_dir) || exit 1
current "$d" || exit 1
echo "installed in $d; it loads at the next login after Apply"
