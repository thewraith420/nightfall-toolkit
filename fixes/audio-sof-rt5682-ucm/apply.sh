#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Board-specific profile and speaker cap: never install it on other hardware,
# even under --force.
if ! has_hardware; then
    echo "this is not a MAX98360A + RT5682 board; refusing (the profile and speaker cap are board-specific)" >&2
    exit 1
fi
owner=$(pkg_owner)
if [ -n "$owner" ]; then
    echo "the '$owner' package already provides $UCM_DIR; not overwriting it" >&2
    exit 1
fi

echo "installing the $DRIVER UCM profile to $UCM_DIR (speaker volume capped at -2 dB)"
$SUDO bash -s -- "$UCM_DIR" "$UCM_SRC" "$UCM_BAK" "$MARKER" "$DRIVER" <<'ROOT'
set -euo pipefail
D="$1"; SRC="$2"; BAK="$3"; MARKER="$4"; DRIVER="$5"
if [ -e "$D" ] && ! grep -qsF "$MARKER" "$D/$DRIVER.conf"; then
    # A hand-installed profile: keep it, once. A second apply never replaces
    # the original backup with our own files.
    if [ -e "$BAK" ]; then
        echo "  $BAK already exists; leaving it and removing the current profile"
        rm -rf "$D"
    else
        mv "$D" "$BAK"
        echo "  kept the previous profile as $BAK"
    fi
fi
install -d -m 0755 "$D"
install -m 0644 "$SRC/$DRIVER.conf" "$D/$DRIVER.conf"
install -m 0644 "$SRC/HiFi.conf" "$D/HiFi.conf"
ROOT

restart_pipewire
