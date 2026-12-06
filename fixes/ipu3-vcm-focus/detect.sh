#!/bin/bash
# exit 0 = needed, 1 = not needed / not applicable, 2 = cannot tell
set -uo pipefail

# FIXER_REPO is normally set by Fix.run(); default it so this still works
# when run by hand (set -u would otherwise kill it outright, which reads
# as "not needed" - a quiet wrong answer rather than a loud one).
FIXER_REPO="${FIXER_REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
# The ak7375 only sits behind an IPU3 CIO2 (8086:9d32). Without one this is
# not applicable - and must not read "cannot tell" just because media-ctl is
# not installed, as it did on an HP x360 with only a USB camera.
PCI_DEVICES="${PCI_DEVICES:-/sys/bus/pci/devices}"
cio2=0
for d in "$PCI_DEVICES"/*; do
    [ "$(cat "$d/vendor" 2>/dev/null):$(cat "$d/device" 2>/dev/null)" = "0x8086:0x9d32" ] && { cio2=1; break; }
done
[ "$cio2" = 1 ] || exit 1
VCM=$("$FIXER_REPO/lib/find-subdev.sh" ak7375) || exit 2
[ -n "$VCM" ] || exit 1          # no VCM on this machine: not applicable

# Test the condition, not our artifact. Keying this off "is the rule file
# present" made an installed-but-ineffective fix report as "not needed",
# which hides a regression instead of surfacing it: the rule can be in place
# while the lens still sits at 0 because the rule never fired, or something
# reset the VCM afterwards. "The file exists" and "the lens is parked
# sensibly" are different questions, and only the second one matters here.
POS=$(v4l2-ctl -d "$VCM" -C focus_absolute 2>/dev/null | grep -oE '[0-9]+$')
[ -n "$POS" ] || exit 2          # control unreadable: cannot tell
[ "$POS" -gt 0 ] && exit 1       # already parked somewhere sensible

echo "VCM at $VCM is parked at 0; no focus default in effect"
exit 0
