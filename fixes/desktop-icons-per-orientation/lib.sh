#!/bin/bash
# Shared by detect/verify/apply/revert. Paths overridable for tests.
FIX_DIR="${FIX_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
UUID=ding@rastersoft.com
DING_SYS="${DING_SYS:-/usr/share/gnome-shell/extensions/$UUID}"
DING_USER="${DING_USER:-${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$UUID}"
UBUNTU_MODE="${UBUNTU_MODE:-/usr/share/gnome-shell/modes/ubuntu.json}"
IIO_DEVICES="${IIO_DEVICES:-/sys/bus/iio/devices}"
MODULE="$FIX_DIR/nightfallPlaces.js"

can_rotate() { ls "$IIO_DEVICES"/iio:device*/in_accel_x_raw >/dev/null 2>&1; }

# The copy GNOME loads. A copy in the home folder wins, except in Ubuntu's
# session, where GNOME Shell refuses a user copy of a session extension
# ("not loading ... as part of session mode").
ubuntu_session() {
    if [ -n "${XDG_CURRENT_DESKTOP:-}" ]; then
        [[ ":${XDG_CURRENT_DESKTOP,,}:" == *:ubuntu:* ]]
    else
        grep -qsF "$UUID" "$UBUNTU_MODE"
    fi
}
ding_dir() {
    if [ -f "$DING_USER/app/fileItem.js" ] && ! { [ -f "$DING_SYS/app/fileItem.js" ] && ubuntu_session; }; then
        echo "$DING_USER"
    elif [ -f "$DING_SYS/app/fileItem.js" ]; then
        echo "$DING_SYS"
    else
        return 1
    fi
}

patched() { grep -qsF 'imports.nightfallPlaces' "$1/app/fileItem.js"; }
current() { patched "$1" && cmp -s "$MODULE" "$1/app/nightfallPlaces.js"; }
