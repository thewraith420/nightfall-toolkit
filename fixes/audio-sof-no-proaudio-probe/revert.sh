#!/bin/bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ -e "$DROPIN" ] && ! ours; then
    echo "$DROPIN was not written by this fix; leaving it alone"
    exit 0
fi
rm -f "$DROPIN"
if [ -e "$DROPIN_BAK" ]; then
    mv "$DROPIN_BAK" "$DROPIN"
    echo "restored the previous $DROPIN"
fi
echo "removed the WirePlumber rule"
restart_wireplumber
