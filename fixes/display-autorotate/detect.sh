#!/bin/bash
# exit 0 = needed, 1 = not needed / not applicable, 2 = cannot tell
set -uo pipefail

# Needs an accelerometer to be worth anything.
HAS=$(gdbus call --system --dest net.hadess.SensorProxy \
        --object-path /net/hadess/SensorProxy \
        --method org.freedesktop.DBus.Properties.Get \
        net.hadess.SensorProxy HasAccelerometer 2>/dev/null || true)
case "$HAS" in *true*) ;; *) exit 1 ;; esac

# Already running ours?
systemctl --user is-enabled chromebook-autorotate.service >/dev/null 2>&1 && exit 1

# Does the desktop already rotate on its own? mutter rotates by itself whenever
# it sees tablet mode from an input device reporting SW_TABLET_MODE. If it is
# managing orientation right now, or any input device can report that switch,
# the problem this fix exists for is absent. Detect the condition, not "is our
# service installed": on an HP x360 with a real switch this used to say Needed
# while GNOME was rotating the screen perfectly well.
managed=$(busctl --user get-property org.gnome.Mutter.DisplayConfig \
    /org/gnome/Mutter/DisplayConfig org.gnome.Mutter.DisplayConfig \
    PanelOrientationManaged 2>/dev/null || true)
case "$managed" in *true*) echo "GNOME is rotating the screen itself"; exit 1 ;; esac

# capabilities/sw is a hex bitmap, lowest word last; SW_TABLET_MODE is bit 1.
INPUT_SYS="${INPUT_SYS:-/sys/class/input}"
for c in "$INPUT_SYS"/input*/capabilities/sw; do
    [ -r "$c" ] || continue
    w=$(awk '{print $NF}' "$c" 2>/dev/null)
    case "$w" in ''|*[!0-9a-fA-F]*) continue ;; esac
    if [ $(( 0x$w & 2 )) -ne 0 ]; then
        echo "GNOME rotates the screen itself in tablet mode ($(cat "${c%/capabilities/sw}/name" 2>/dev/null) reports it)"
        exit 1
    fi
done

echo "accelerometer present, but no tablet-mode switch, so GNOME never rotates the screen"
exit 0
