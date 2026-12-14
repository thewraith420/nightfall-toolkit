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

# What the keyboard database (ours, upstream's, or someone's) maps the lock key
# to, lowercased; empty when nothing does, and the kernel's KEY_SLEEP stands.
lock_key_value() {
    local m
    m=$(cat "$DMI_MODALIAS" 2>/dev/null) || return 0
    if command -v "$SYSTEMD_HWDB" >/dev/null 2>&1; then
        "$SYSTEMD_HWDB" query "evdev:atkbd:$m"
    else
        "$UDEVADM" hwdb --test="evdev:atkbd:$m"
    fi 2>/dev/null | sed -n "s/^KEYBOARD_KEY_${LOCK_SCANCODE}=!*//Ip" | tail -1 | tr 'A-Z' 'a-z'
}

# The key name to map the lock key to: whichever kernel key GNOME's Lock Screen
# binding (XF86ScreenSaver) lands on here. Mutter looks accelerator names up
# case-insensitively, and a libxkbcommon that also knows the newer
# XF86Screensaver returns that one, which sits on KEY_SCREENSAVER (581); then
# the traditional KEY_COFFEE (152) reaches GNOME as XF86ScreenSaver and matches
# nothing. Found on JOXER (libxkbcommon 1.13.1), also true of 1.7.0. An older
# libxkbcommon returns XF86ScreenSaver, on 152. Without python3 or
# libxkbcommon there is no Wayland desktop to ask, and 152 is the X11 answer.
# LOCK_TARGET overrides it for tests.
lock_target() {
    [ -n "${LOCK_TARGET:-}" ] && { echo "$LOCK_TARGET"; return 0; }
    local code
    code=$(python3 -I - 2>/dev/null <<'PY'
import ctypes as C
x = C.CDLL("libxkbcommon.so.0")
P = C.c_void_p
x.xkb_keysym_from_name.restype = C.c_uint32
x.xkb_keysym_from_name.argtypes = [C.c_char_p, C.c_int]
x.xkb_context_new.restype = P
x.xkb_context_new.argtypes = [C.c_int]
x.xkb_keymap_new_from_names.restype = P
x.xkb_keymap_new_from_names.argtypes = [P, P, C.c_int]
for f in (x.xkb_keymap_min_keycode, x.xkb_keymap_max_keycode):
    f.restype = C.c_uint32
    f.argtypes = [P]
x.xkb_keymap_key_get_syms_by_level.argtypes = [P, C.c_uint32, C.c_uint32, C.c_uint32,
                                               C.POINTER(C.POINTER(C.c_uint32))]
want = x.xkb_keysym_from_name(b"XF86ScreenSaver", 1)   # 1: case-insensitive, as mutter does
ctx = x.xkb_context_new(0)
km = x.xkb_keymap_new_from_names(ctx, None, 0) if ctx else None
if want and km:
    for kc in range(x.xkb_keymap_min_keycode(km), x.xkb_keymap_max_keycode(km) + 1):
        syms = C.POINTER(C.c_uint32)()
        n = x.xkb_keymap_key_get_syms_by_level(km, kc, 0, 0, C.byref(syms))
        if n > 0 and want in syms[:n]:
            print(kc - 8)    # XKB keycodes are kernel key codes + 8
            break
PY
)
    case "$code" in 581) echo screensaver ;; *) echo coffee ;; esac
}

# The kernel key code behind a keyboard-database key name, for the names that
# can mean Lock Screen (coffee and screenlock are the same key).
lock_name_code() {
    case "$1" in coffee|screenlock) echo 152 ;; screensaver) echo 581 ;; esac
}

# The lock key's state: "sleep" (nothing remaps it, so it suspends), "wrong"
# (mapped to a lock key GNOME's binding does not match, so it does nothing),
# or "ok". A rule mapping it to anything else is someone's choice and left be.
lock_key_state() {
    local v vc tc
    v=$(lock_key_value)
    [ -n "$v" ] || { echo sleep; return; }
    vc=$(lock_name_code "$v"); tc=$(lock_name_code "$(lock_target)")
    if [ -n "$vc" ] && [ "$vc" != "$tc" ]; then echo wrong; else echo ok; fi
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
# lock key most likely does nothing in it yet: the desktop's libinput opened
# the keyboard at login, and libevdev drops any key code the device did not
# advertise at that moment (the new one was not, KEY_SLEEP was). A "change"
# uevent does not make it look again; the next login does. Expected from
# libevdev rather than shown on hardware: on JOXER the key also failed after a
# fresh login, which turned out to be the KEY_COFFEE mapping (lock_target).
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
