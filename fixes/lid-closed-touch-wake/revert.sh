#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ -e "$HOOK" ] && ! grep -qsF "$MARKER" "$HOOK"; then
    echo "$HOOK was not installed by this fix; leaving it alone"
    exit 0
fi
$SUDO bash -s -- "$HOOK" <<'ROOT'
set -euo pipefail
rm -f "$1"
ROOT
echo "removed $HOOK; touch devices keep their normal wake setting"
