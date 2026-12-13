#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ -s "$STATE" ]; then
    while read -r s k a; do
        [ -n "$s" ] && edit_list remove "$s" "$k" "$a" && echo "unbound $a ($k)"
    done < "$STATE"
    rm -f "$STATE"
fi
if [ -e "$HWDB" ]; then
    if grep -qsF "$MARKER" "$HWDB"; then
        $SUDO bash -s -- "$HWDB" "$UDEVADM" "$SYSTEMD_HWDB" <<'ROOT'
set -euo pipefail
rm -f "$1"
if command -v "$3" >/dev/null 2>&1; then "$3" update; else "$2" hwdb --update; fi
"$2" trigger --subsystem-match=input --action=change
ROOT
        echo "the lock key sends Sleep again"
    else
        echo "$HWDB was not installed by this fix; leaving it alone"
    fi
fi
