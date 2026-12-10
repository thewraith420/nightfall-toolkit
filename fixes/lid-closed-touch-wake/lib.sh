#!/bin/bash
# Shared by detect/verify/apply/revert. Paths overridable for tests.
FIX_DIR="${FIX_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
HOOK_SRC="$FIX_DIR/nightfall-lid-wake"
HOOK_DIR="${HOOK_DIR:-/usr/lib/systemd/system-sleep}"
HOOK="$HOOK_DIR/nightfall-lid-wake"
MARKER="Installed by nightfall-toolkit (lid-closed-touch-wake)"
LID_STATE_GLOB="${LID_STATE_GLOB:-/proc/acpi/button/lid/*/state}"
export I2C_DEVICES LID_STATE_GLOB LID_WAKE_STATE

have_lid() {
    local f
    for f in $LID_STATE_GLOB; do [ -r "$f" ] && return 0; done
    return 1
}
ours() { grep -qsF "$MARKER" "$HOOK" && [ -x "$HOOK" ]; }
touch_devices() { sh "$HOOK_SRC" list; }
armed() {   # devices that can wake the machine right now
    local d
    for d in $(touch_devices); do
        [ "$(cat "$d/power/wakeup" 2>/dev/null)" = enabled ] && echo "$d"
    done
}
describe() {   # "Elan Touchpad" etc., from the input device's name
    local n
    n=$(cat $(find -L "$1" -maxdepth 4 -path '*/input/input*/name' 2>/dev/null | head -1) 2>/dev/null)
    echo "${n:-${1##*/}}"
}
