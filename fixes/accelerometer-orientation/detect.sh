#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# exit 0 = needed, 1 = not needed / not applicable, 2 = cannot tell
set -uo pipefail
RULES="${RULES:-/etc/udev/rules.d/60-chromebook-accelerometer.rules}"
[ -e "$RULES" ] && exit 1

have_accel=0
for f in "${IIO_SYS:-/sys/bus/iio/devices}"/iio:device*/name; do
    grep -qs "cros-ec-accel" "$f" && have_accel=1
done
[ "$have_accel" = "1" ] || exit 1

# Another rule already doing this?
grep -rqs "IIO_SENSOR_PROXY_TYPE" "${UDEV_RULES_D:-/etc/udev/rules.d}/" && exit 1

# The two problems this fixes are readings never arriving and the axes being
# wrong. Ask iio-sensor-proxy whether readings arrive: monitor-sensor prints a
# real orientation once one does. Detect that condition rather than "is our
# rule installed" - on an HP x360, whose EC delivers readings fine, this used
# to say Needed while the screen was rotating correctly.
#
# A known mount matrix that is not configured is still needed even when
# readings arrive: there the screen rotates, but the wrong way.
PRODUCT=$(cat "${DMI_PRODUCT_NAME:-/sys/class/dmi/id/product_name}" 2>/dev/null || true)
case "$PRODUCT" in
    Nocturne) echo "cros-ec-accel present; this model needs a mount matrix and has none configured"; exit 0 ;;
esac

MONITOR_SENSOR="${MONITOR_SENSOR:-monitor-sensor}"
command -v "$MONITOR_SENSOR" >/dev/null 2>&1 || {
    echo "cannot tell whether accelerometer readings arrive (monitor-sensor, from iio-sensor-proxy, is not installed)"
    exit 2; }
# A coprocess, so the answer comes as soon as the first reading does and the
# monitor is stopped there, instead of every status sweep waiting out the
# whole timeout.
W="${ACCEL_WAIT:-3}"
got=0
coproc MS { exec timeout "$W" "$MONITOR_SENSOR" --accel 2>/dev/null; }
# Copy the pid and dup the read end at once: bash unsets MS and MS_PID (and
# may close the fd) as soon as the coprocess exits, and under set -u the
# later kill then died on an unbound MS_PID with exit 1 - "not needed" - on
# exactly the machines where no readings arrive, whenever the monitor's own
# timeout won the race with read's.
ms_pid=$MS_PID
exec {ms_fd}<&"${MS[0]}"
while IFS= read -r -t "$W" line <&"$ms_fd"; do
    if [[ "$line" =~ orientation(\ changed)?:\ *(normal|left-up|right-up|bottom-up) ]]; then got=1; break; fi
done
exec {ms_fd}<&-
kill "$ms_pid" 2>/dev/null; wait "$ms_pid" 2>/dev/null
if [ "$got" = 1 ]; then
    echo "iio-sensor-proxy is receiving accelerometer readings"
    exit 1
fi

echo "cros-ec-accel present, but iio-sensor-proxy receives no readings from it"
exit 0
