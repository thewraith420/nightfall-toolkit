#!/bin/bash
# 0 = our hook is installed, 3 = no touch device can wake the machine anyway
# (disabled by something else), 1 = not applied
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if ours; then
    echo "touchpad and touchscreen wake is turned off whenever the machine sleeps with the lid closed"
    exit 0
fi
if [ -n "$(touch_devices)" ] && [ -z "$(armed)" ]; then
    echo "no touchpad or touchscreen can wake this machine at all (turned off by something else, not this fix)"
    exit 3
fi
exit 1
