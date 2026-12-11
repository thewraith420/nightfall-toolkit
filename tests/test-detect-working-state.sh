#!/bin/bash
# Three detects that used to ask "is our fix installed?" instead of "is the
# problem there?", and so said Needed on an HP x360 whose rotation and
# brightness already worked. Each now checks the working state. Fixtures only:
# fake sysfs trees and stub busctl/gdbus/monitor-sensor on PATH.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
expect() { local name="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local got=$?
    if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name  (want $want, got $got)"; fi; }
mkdir -p "$T/bin"
stub() { printf '#!/bin/sh\n%s\n' "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
P="$T/bin:$PATH"

echo "=== display-autorotate ==="
DA="$REPO/fixes/display-autorotate/detect.sh"
stub gdbus 'echo "(<true>,)"'                       # SensorProxy HasAccelerometer
stub systemctl 'exit 1'                              # our service not enabled
stub busctl 'echo "${MANAGED:-b false}"'             # PanelOrientationManaged
input() {   # input <sw bitmap>...: one fake input device per bitmap
    rm -rf "$T/input"; local i=0
    for b in "$@"; do mkdir -p "$T/input/input$i/capabilities"; echo "$b" > "$T/input/input$i/capabilities/sw"
        echo "dev$i" > "$T/input/input$i/name"; i=$((i+1)); done; }
da() { env PATH="$P" INPUT_SYS="$T/input" "$@" "$DA"; }
input 1 0 140;      expect "no tablet switch: needed"                     0 da
input 1 2;          expect "a tablet-mode switch: not needed"             1 da
input 3;            expect "lid + tablet bits together: not needed"       1 da
input "0 2";        expect "multi-word bitmap, bit in last word"          1 da
input "2 0";        expect "bit 1 of a higher word is not SW_TABLET_MODE" 0 da
input 0;            expect "mutter managing rotation: not needed"         1 da MANAGED="b true"
stub gdbus 'echo "(<false>,)"'
input 0;            expect "no accelerometer: not applicable"             1 da
stub gdbus 'echo "(<true>,)"'

echo "=== backlight-permissions ==="
BP="$REPO/fixes/backlight-permissions/detect.sh"
mkdir -p "$T/bl/intel_backlight"; : > "$T/bl/intel_backlight/brightness"; chmod 0444 "$T/bl/intel_backlight/brightness"
bp() { env PATH="$P" BACKLIGHT_SYS="$T/bl" RULES="$T/none" BUSCTL="$T/bin/busctl" "$@" "$BP"; }
stub busctl 'echo ".SetBrightness                 method    ssu       -   -"'
if [ "$(id -u)" = 0 ]; then echo "(running as root: the write-permission cases are meaningless, skipped)"; else
expect "logind can set it: not needed"                                    1 bp
stub busctl 'exit 1'
expect "unwritable and no logind path: needed"                            0 bp
stub busctl 'echo ".SetBrightnessX  method"'
expect "a different method name does not count"                           0 bp
chmod 0644 "$T/bl/intel_backlight/brightness"
expect "writable: not needed"                                             1 bp
fi

echo "=== accelerometer-orientation ==="
AO="$REPO/fixes/accelerometer-orientation/detect.sh"
mkdir -p "$T/iio/iio:device0" "$T/rules"; echo cros-ec-accel > "$T/iio/iio:device0/name"; echo Joxer > "$T/product"
ao() { env PATH="$P" IIO_SYS="$T/iio" UDEV_RULES_D="$T/rules" RULES="$T/rules/none" DMI_PRODUCT_NAME="$T/product" \
           MONITOR_SENSOR="$T/bin/monitor-sensor" ACCEL_WAIT=2 "$@" "$AO"; }
stub monitor-sensor 'echo "+++ iio-sensor-proxy appeared"; echo "=== Has accelerometer (orientation: undefined)"; sleep 0.2; echo "    Accelerometer orientation changed: left-up"; sleep 5'
expect "readings arrive: not needed"                                      1 ao
stub monitor-sensor 'echo "=== Has accelerometer (orientation: normal, tilt: vertical)"; sleep 5'
expect "orientation in the first line counts"                             1 ao
stub monitor-sensor 'echo "=== Has accelerometer (orientation: undefined)"; sleep 5'
expect "no readings: needed"                                              0 ao
# A monitor that exits at once: bash then unsets the coprocess's MS_PID, and
# under set -u a kill "$MS_PID" died with exit 1 ("not needed") - the same
# race that made the case above fail intermittently.
stub monitor-sensor 'echo "=== Has accelerometer (orientation: undefined)"'
for i in 1 2 3; do expect "no readings, monitor exits at once (run $i): needed" 0 ao; done
expect "monitor-sensor missing: cannot tell"                              2 ao MONITOR_SENSOR=/nonexistent
echo Nocturne > "$T/product"
stub monitor-sensor 'echo "=== Has accelerometer (orientation: normal)"; sleep 5'
expect "known matrix not configured: needed even with readings"          0 ao
echo Joxer > "$T/product"
echo 'ENV{IIO_SENSOR_PROXY_TYPE}="iio-poll-accel"' > "$T/rules/61-other.rules"
stub monitor-sensor 'echo "=== Has accelerometer (orientation: undefined)"; sleep 5'
expect "another rule already polls: not needed"                           1 ao
rm "$T/rules/61-other.rules"; echo x > "$T/iio/iio:device0/name"
expect "no cros-ec-accel: not applicable"                                 1 ao

echo "=== tablet-mode-switch (by capability, not name) ==="
TM="$REPO/fixes/tablet-mode-switch/detect.sh"
stub systemctl 'exit 1'; stub busctl 'echo "b false"'
tm() { env PATH="$P" INPUT_SYS="$T/input" IIO_SYS="$T/iio" "$@" "$TM"; }
echo cros-ec-accel > "$T/iio/iio:device0/name"
if [ -e /dev/uinput ]; then
    input 1 0;  expect "accelerometer but no switch anywhere: needed"   0 tm
    input 0 3;  expect "cros_ec_buttons-style lid+tablet bits: not needed"  1 tm
    input 2;    expect "a switch not named Tablet Mode: not needed"         1 tm
fi

echo "=== IPU3 fixes identify hardware by PCI id ==="
pci() { rm -rf "$T/pci/$1"; mkdir -p "$T/pci/$1/iommu_group"; echo "$2" > "$T/pci/$1/vendor"; echo "$3" > "$T/pci/$1/device"; echo DMA > "$T/pci/$1/iommu_group/type"; }
pci imgu 0x8086 0x465d    # ADL IPU6 at 00:05.0
expect "iommu: an IPU6 at the ImgU's slot is not it"        1 env IMGU="$T/pci/imgu" "$REPO/fixes/ipu3-imgu-iommu/detect.sh"
echo identity > "$T/pci/imgu/iommu_group/type"   # mainline's VT-d quirk passes IPUs through
expect "iommu verify: an IPU6 is not 'already safe'"        1 env IMGU="$T/pci/imgu" FIXER_REPO="$REPO" PROC_CMDLINE=/dev/null "$REPO/fixes/ipu3-imgu-iommu/verify.sh"
echo DMA > "$T/pci/imgu/iommu_group/type"
expect "grableak: an IPU6 is not an ImgU"                   1 env IMGU="$T/pci/imgu" "$REPO/fixes/ipu3-imgu-grableak/detect.sh"
pci imgu 0x8086 0x1919
expect "iommu: a real ImgU in a DMA domain is flagged"      0 env IMGU="$T/pci/imgu" PROC_CMDLINE=/dev/null FIXER_REPO="$REPO" "$REPO/fixes/ipu3-imgu-iommu/detect.sh"
pci cio2 0x8086 0xa0f0    # Wi-Fi at 00:14.3 on newer chips
expect "ipu3-camera: Wi-Fi at the CIO2's slot is not it"    1 env CIO2="$T/pci/cio2" "$REPO/fixes/ipu3-camera/detect.sh"
rm -rf "$T/pci"; pci wifi 0x8086 0xa0f0
expect "vcm: no CIO2 means not applicable, not 'cannot tell'" 1 env PCI_DEVICES="$T/pci" PATH="/usr/bin:/bin" "$REPO/fixes/ipu3-vcm-focus/detect.sh"

echo "=== zram-swap: needed only for eMMC, otherwise available ==="
ZR="$REPO/fixes/zram-swap/detect.sh"
stub modinfo 'exit 0'; stub findmnt "echo \"\$FINDMNT_SRC\""
swaps() { printf 'Filename\tType\tSize\tUsed\tPriority\n' > "$T/swaps"; [ $# -gt 0 ] && printf '%s\t%s\t4194304\t0\t-2\n' "$1" "$2" >> "$T/swaps"; }
zr() { env PATH="$P" MODINFO="$T/bin/modinfo" PROC_SWAPS="$T/swaps" ZRAM_GENERATOR_CONF="$T/none" SYSTEMD_SYSTEM_DIR="$T/none" "$@" "$ZR"; }
swaps /dev/mmcblk0p3 partition;  expect "swap partition on eMMC: needed"        0 zr
swaps /swap.img file;            expect "swap file on eMMC: needed"             0 zr FINDMNT_SRC=/dev/mmcblk1p2
swaps /swap.img file;            expect "swap file on UFS (sda): available"     4 zr FINDMNT_SRC=/dev/sda2
swaps;                           expect "no swap at all: available"             4 zr
swaps /dev/zram0 partition;      expect "zram already swapping: not needed"     1 zr
mkdir -p "$T/units"; : > "$T/units/zramswap.service"; swaps /dev/zram0 partition
expect "hand-rolled zram unit: needed (it races the module)" 0 zr SYSTEMD_SYSTEM_DIR="$T/units"

echo "=== nightfall-default is an option, not a fault ==="
ND="$REPO/fixes/nightfall-default/detect.sh"
printf 'GRUB_DEFAULT=0\n' > "$T/grub"; printf '### BEGIN nightfall-boot-manager ###\n' > "$T/custom.cfg"
printf 'outcome: booted user selection\nchosen_by=user\n' > "$T/nf.log"
expect "proven Nightfall, distro default: available (4)"     4 env GRUB_DEFAULT_FILE="$T/grub" CUSTOM_CFG="$T/custom.cfg" NIGHTFALL_LOG="$T/nf.log" "$ND"

echo "=== registry: exit 4 is the available state ==="
mkdir -p "$T/fx/opt"; printf 'id: opt\ncategory: system\nname: x\n' > "$T/fx/opt/fix.yaml"
printf '#!/bin/sh\nexit 4\n' > "$T/fx/opt/detect.sh"; chmod +x "$T/fx/opt/detect.sh"
st=$(python3 -c "
import sys; sys.path.insert(0, '$REPO/lib')
from pathlib import Path
from registry import Fix
print(Fix.load(Path('$T/fx/opt')).status()[0])")
[ "$st" = available ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  registry maps exit 4 to '$st', want available"; }

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
