#!/bin/bash
# 0 = our rule is installed, 3 = another rule already disables Pro Audio,
# 1 = not applied
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if ours; then
    echo "WirePlumber rule installed: $DROPIN"
    exit 0
fi
if f=$(foreign_rule); then
    echo "Pro Audio probing is disabled by $f, not by this fix"
    exit 3
fi
exit 1
