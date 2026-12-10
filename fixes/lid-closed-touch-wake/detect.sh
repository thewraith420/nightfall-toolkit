#!/bin/bash
# exit 0 = needed, 1 = not needed / not applicable
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

have_lid || exit 1           # no lid to close: nothing to guard
ours && exit 1
a=$(armed)
[ -n "$a" ] || exit 1        # no touch device can wake it (or something already stopped it)
names=$(for d in $a; do describe "$d"; done | sort -u | paste -sd, - | sed 's/,/, /g')
echo "$names can wake the machine with the lid closed: in a bag, pressure on the lid wakes it again and again and drains the battery"
exit 0
