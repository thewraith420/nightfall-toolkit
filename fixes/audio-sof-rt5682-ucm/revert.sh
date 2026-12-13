#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Each half only if it is ours; "" tells the root step to leave it.
d="$UCM_DIR"; w="$WP_DST"
if [ -e "$UCM_DIR" ] && ! ours; then
    echo "the profile in $UCM_DIR was not installed by this fix; leaving it alone"
    d=""
fi
if [ -e "$WP_DST" ] && ! wp_ours; then
    echo "$WP_DST was not installed by this fix; leaving it alone"
    w=""
fi
[ -z "$d" ] && [ -z "$w" ] && exit 0
$SUDO bash -s -- "$d" "$UCM_BAK" "$w" "$WP_BAK" <<'ROOT'
set -euo pipefail
D="$1"; BAK="$2"; W="$3"; WBAK="$4"
if [ -n "$D" ]; then
    rm -rf "$D"
    if [ -e "$BAK" ]; then
        mv "$BAK" "$D"
        echo "  restored the previous profile from $BAK"
    fi
fi
if [ -n "$W" ]; then
    rm -f "$W"
    if [ -e "$WBAK" ]; then
        mv "$WBAK" "$W"
        echo "  restored the previous $W from $WBAK"
    fi
fi
ROOT
[ -n "$d" ] && echo "removed the $DRIVER UCM profile"
[ -n "$w" ] && echo "removed $WP_DST"
restart_pipewire
