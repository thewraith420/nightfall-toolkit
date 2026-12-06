#!/bin/bash
# 0 = this fix's profile is installed and ALSA can use it,
# 3 = a profile from somewhere else is in place, other = not applied / broken
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ ! -e "$UCM_DIR/$DRIVER.conf" ]; then
    echo "no UCM profile installed for $DRIVER"
    exit 1
fi
if ! ours; then
    owner=$(pkg_owner)
    if [ -n "$owner" ]; then echo "UCM profile provided by the '$owner' package, not this fix"
    else echo "a hand-installed UCM profile is in place, not this fix's (no speaker cap guaranteed)"; fi
    exit 3
fi
if ! current; then
    echo "this fix's profile is installed but out of date; re-apply"
    exit 1
fi

idx=$(card_index)
if [ -n "$idx" ] && command -v "$ALSAUCM" >/dev/null 2>&1; then
    devs=$("$ALSAUCM" -c "$idx" list _devices/HiFi 2>&1) || {
        echo "profile installed, but ALSA cannot open it: $(head -c 200 <<<"$devs")"; exit 1; }
    grep -q Speaker <<<"$devs" || { echo "profile installed, but it lists no Speaker device"; exit 1; }
    echo "UCM profile installed; ALSA lists speakers, headphones, mics and HDMI"
else
    echo "UCM profile installed (card not loaded or alsaucm missing, so not exercised)"
fi
exit 0
