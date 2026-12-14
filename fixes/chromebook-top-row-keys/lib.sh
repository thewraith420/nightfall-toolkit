#!/bin/bash
# Shared by detect/verify/apply/revert. Paths and tools overridable for tests.
FIX_DIR="${FIX_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
SERIO_DEVICES="${SERIO_DEVICES:-/sys/bus/serio/devices}"
DMI_MODALIAS="${DMI_MODALIAS:-/sys/class/dmi/id/modalias}"
HWDB_DIR="${HWDB_DIR:-/etc/udev/hwdb.d}"
HWDB="$HWDB_DIR/61-nightfall-chromebook-lock-key.hwdb"
UDEVADM="${UDEVADM:-udevadm}"
# systemd-hwdb does what "udevadm hwdb" did; the udevadm form is deprecated and
# says so on every update. udevadm stays as the fallback where it is missing.
SYSTEMD_HWDB="${SYSTEMD_HWDB:-systemd-hwdb}"
GSETTINGS="${GSETTINGS:-gsettings}"
STATE="${TOPROW_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/chromebook-fixer/top-row-keys}"
MARKER="Installed by nightfall-toolkit (chromebook-top-row-keys)"
LOCK_SCANCODE=5d     # measured on JOXER; the kernel's default for it is KEY_SLEEP

# The top row's scancodes, from the firmware (ChromeOS "Vivaldi" keyboards).
physmap() {
    local f
    for f in "$SERIO_DEVICES"/serio*/function_row_physmap; do
        [ -r "$f" ] && { tr 'A-F' 'a-f' < "$f"; return 0; }
    done
    return 1
}
has_code() { tr ' ' '\n' <<<"$1" | grep -qx "$2"; }

# Does any keyboard-database rule (ours, upstream's, or someone's) remap the
# lock key? Without one the kernel's KEY_SLEEP stands, and pressing it sleeps.
lock_key_remapped() {
    local m
    m=$(cat "$DMI_MODALIAS" 2>/dev/null) || return 1
    if command -v "$SYSTEMD_HWDB" >/dev/null 2>&1; then
        "$SYSTEMD_HWDB" query "evdev:atkbd:$m"
    else
        "$UDEVADM" hwdb --test="evdev:atkbd:$m"
    fi 2>/dev/null | grep -qi "^KEYBOARD_KEY_${LOCK_SCANCODE}="
}

# When the running GNOME session started, in epoch seconds (SESSION_START
# overrides it for tests). Fails when there is no gnome-shell of this user's.
session_start() {
    [ -n "${SESSION_START:-}" ] && { echo "$SESSION_START"; return 0; }
    local pid et
    pid=$(pgrep -u "$(id -u)" -xo gnome-shell 2>/dev/null) || return 1
    et=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
    [ -n "$et" ] || return 1
    echo $(( $(date +%s) - et ))
}

# Did the running session start before this fix's remap was written? Then the
# lock key does nothing in it yet: the desktop's libinput opened the keyboard
# at login, and libevdev drops any key code the device did not advertise at
# that moment (KEY_COFFEE was not, KEY_SLEEP was). A "change" uevent does not
# make it look again; the next login does. Seen on JOXER: verify passed, the
# kernel sent 152, and GNOME never saw it.
session_predates_remap() {
    local s m
    s=$(session_start) || return 1
    m=$(stat -c %Y "$HWDB" 2>/dev/null) || return 1
    [ "$s" -lt "$m" ]
}

have_gnome() { "$GSETTINGS" get org.gnome.desktop.wm.keybindings toggle-fullscreen >/dev/null 2>&1; }
bound() {   # bound <schema> <key> <accelerator>
    "$GSETTINGS" get "$1" "$2" 2>/dev/null | grep -qF "'$3'"
}

# What GNOME needs, as "schema key accelerator" lines, for the keys this
# top row actually has: 91 is KEY_FULL_SCREEN (XF86FullScreen) and 92 is
# KEY_SCALE (XF86LaunchA) in the kernel's default map.
wanted_bindings() {
    local pm="$1"
    have_gnome || return 0
    has_code "$pm" 91 && echo "org.gnome.desktop.wm.keybindings toggle-fullscreen XF86FullScreen"
    has_code "$pm" 92 && echo "org.gnome.shell.keybindings toggle-overview XF86LaunchA"
    return 0
}
missing_bindings() {
    local s k a
    while read -r s k a; do
        [ -n "$s" ] && ! bound "$s" "$k" "$a" && echo "$s $k $a"
    done < <(wanted_bindings "$1")
}

# Add or remove one accelerator in a GSettings string list, keeping the rest.
edit_list() {   # edit_list add|remove <schema> <key> <accelerator>
    python3 - "$GSETTINGS" "$@" <<'PY'
import ast, subprocess, sys
gs, op, schema, key, acc = sys.argv[1:6]
cur = subprocess.run([gs, "get", schema, key], capture_output=True, text=True, check=True).stdout.strip()
if cur.startswith("@as "):
    cur = cur[4:]
vals = ast.literal_eval(cur)
if op == "add" and acc not in vals:
    vals.append(acc)
elif op == "remove":
    vals = [v for v in vals if v != acc]
else:
    sys.exit(0)
subprocess.run([gs, "set", schema, key, str(vals)], check=True)
PY
}
