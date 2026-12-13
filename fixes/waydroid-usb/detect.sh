#!/bin/bash
# 0 = needed: passthrough was applied and has since been lost
# 4 = available: never applied. Giving Android every USB device is an
#     option, not a fault, so a fresh install is not "needed".
# 1 = not needed / waydroid not set up
set -uo pipefail
FIXER_REPO="${FIXER_REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
NODES="${WAYDROID_CONFIG_NODES:-/var/lib/waydroid/lxc/waydroid/config_nodes}"
LXCPY="${WAYDROID_LXC_PY:-/usr/lib/waydroid/tools/helpers/lxc.py}"
. "$FIXER_REPO/lib/orig-backup.sh"
[ -f "$NODES" ] || exit 1                     # waydroid not initialised

if ! grep -q "dev/bus/usb" "$NODES" 2>/dev/null; then
    if orig_replaced "$NODES"; then
        echo "waydroid regenerated its container config and dropped USB passthrough; apply again"
        exit 0
    fi
    echo "Android apps in Waydroid cannot use USB devices (security keys, serial adapters); this would give them all of them"
    exit 4
fi
# The live config has it, but a waydroid upgrade may have replaced the
# generator: USB passthrough then disappears the next time the config is
# regenerated.
if [ -f "$LXCPY" ] && ! grep -q "dev/bus/usb" "$LXCPY" && [ -f "$LXCPY.chromebook-fixer.orig" ]; then
    echo "a waydroid update replaced the patched lxc.py; apply again, or USB passthrough goes the next time waydroid regenerates its config"
    exit 0
fi
exit 1
