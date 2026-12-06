#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ -e "$UCM_DIR" ] && ! ours; then
    echo "the profile in $UCM_DIR was not installed by this fix; leaving it alone"
    exit 0
fi
$SUDO bash -s -- "$UCM_DIR" "$UCM_BAK" <<'ROOT'
set -euo pipefail
D="$1"; BAK="$2"
rm -rf "$D"
if [ -e "$BAK" ]; then
    mv "$BAK" "$D"
    echo "  restored the previous profile from $BAK"
fi
ROOT
echo "removed the $DRIVER UCM profile"
restart_pipewire
