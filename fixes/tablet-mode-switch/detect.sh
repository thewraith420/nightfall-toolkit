#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# exit 0 = needed, 1 = not needed / not applicable, 2 = cannot tell
set -uo pipefail

systemctl is-active --quiet chromebook-tablet-switch.service 2>/dev/null && exit 1
[ -e /dev/uinput ] || exit 2                    # cannot create the device

# Does anything already report a tablet-mode switch?
# By capability, not by name: capabilities/sw is a hex bitmap, lowest word
# last, and SW_TABLET_MODE is bit 1. Devices that report it are not always
# called "Tablet Mode" (Intel Virtual Switches, cros_ec_buttons).
for c in "${INPUT_SYS:-/sys/class/input}"/input*/capabilities/sw; do
    [ -r "$c" ] || continue
    w=$(awk '{print $NF}' "$c" 2>/dev/null)
    case "$w" in ''|*[!0-9a-fA-F]*) continue ;; esac
    [ $(( 0x$w & 2 )) -ne 0 ] && exit 1
done

# Is mutter already managing panel orientation by some other means?
managed=$(busctl --user get-property org.gnome.Mutter.DisplayConfig \
    /org/gnome/Mutter/DisplayConfig org.gnome.Mutter.DisplayConfig \
    PanelOrientationManaged 2>/dev/null || true)
case "$managed" in *true*) exit 1 ;; esac

# Only worth it where there is an accelerometer to rotate from.
grep -qs . "${IIO_SYS:-/sys/bus/iio/devices}"/iio:device*/name 2>/dev/null || exit 1

echo "accelerometer present but nothing reports SW_TABLET_MODE, so GNOME will not auto-rotate"
exit 0
