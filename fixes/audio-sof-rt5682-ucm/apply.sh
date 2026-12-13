#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# The profile and its speaker cap are only right for a card that has every
# device and control they use. Checked here too, since --force skips detect.
idx=$(card_index)
if [ -z "$idx" ]; then
    echo "no $DRIVER sound card is loaded; refusing (cannot check the profile fits)" >&2
    exit 1
fi
if ! out=$(profile_fits "$idx"); then
    echo "refusing: $out" >&2
    exit 1
fi
owner=$(pkg_owner)
if [ -n "$owner" ]; then
    echo "the '$owner' package already provides $UCM_DIR; not overwriting it" >&2
    exit 1
fi

echo "installing the $DRIVER UCM profile to $UCM_DIR (speaker volume capped at -2 dB)"
echo "and $WP_DST (the internal mic becomes the default input)"
$SUDO bash -s -- "$UCM_DIR" "$UCM_SRC" "$UCM_BAK" "$MARKER" "$DRIVER" \
    "$WP_SRC" "$WP_DST" "$WP_BAK" <<'ROOT'
set -euo pipefail
D="$1"; SRC="$2"; BAK="$3"; MARKER="$4"; DRIVER="$5"
WSRC="$6"; WDST="$7"; WBAK="$8"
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
# A file of the same name that is not ours is kept, once, like the profile.
if [ -e "$WDST" ] && ! grep -qsF "$MARKER" "$WDST" && [ ! -e "$WBAK" ]; then
    mv "$WDST" "$WBAK"
    echo "  kept the previous $WDST as $WBAK"
fi
install -d -m 0755 "$(dirname "$WDST")"
install -m 0644 "$WSRC" "$WDST"
ROOT

restart_pipewire
