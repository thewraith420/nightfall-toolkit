#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

pm=$(physmap) || { echo "no ChromeOS top-row keyboard here (no function_row_physmap)" >&2; exit 1; }

wrote=""
if ! lock_key_remapped; then
    wrote=1
    echo "mapping the lock key to Lock Screen instead of Sleep (system-wide, also at the login screen)"
    $SUDO bash -s -- "$HWDB" "$MARKER" "$LOCK_SCANCODE" "$UDEVADM" "$SYSTEMD_HWDB" <<'ROOT'
set -euo pipefail
HWDB="$1"; MARKER="$2"; CODE="$3"; UDEVADM="$4"; SDHWDB="$5"
install -d -m 0755 "$(dirname "$HWDB")"
cat > "$HWDB" <<HW
# $MARKER.
# ChromeOS keyboards' lock key sends scancode $CODE, which the kernel maps to
# KEY_SLEEP: pressing it suspends the machine. Map it to KEY_SCREENLOCK
# (KEY_COFFEE, XF86ScreenSaver), which GNOME already binds to Lock Screen.
evdev:atkbd:dmi:bvn*:bvr*:bd*:svnGoogle:pn*:pvr*
 KEYBOARD_KEY_$CODE=coffee
HW
chmod 0644 "$HWDB"
if command -v "$SDHWDB" >/dev/null 2>&1; then "$SDHWDB" update; else "$UDEVADM" hwdb --update; fi
"$UDEVADM" trigger --subsystem-match=input --action=change
ROOT
fi

mkdir -p "$(dirname "$STATE")"
while read -r s k a; do
    [ -n "$s" ] || continue
    edit_list add "$s" "$k" "$a"
    echo "$s $k $a" >> "$STATE"     # revert removes only what was added here
    echo "bound $a in GNOME ($k)"
done < <(missing_bindings "$pm")

# Last, so it is the line the GUI leaves on screen. The kernel has the new key
# now, but a desktop that was already running dropped it (see
# session_predates_remap in lib.sh), whichever desktop it is.
if [ -n "$wrote" ]; then
    echo "Log out and back in for the lock key to work: the desktop read the keyboard's keys when this session started. A reboot does it too, and also covers the login screen."
fi
