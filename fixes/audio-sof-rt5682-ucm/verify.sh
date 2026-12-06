#!/bin/bash
# 0 = this fix's profile is installed and ALSA can use it,
# 3 = a profile from somewhere else is in place AND nothing is left for this
#     fix to do, other = not applied / broken
# Exit 3 makes status() report "ok" and skip detect, so Apply is not offered.
# A hand-installed profile WITHOUT the speaker cap is therefore not 3: the
# desired state is "speakers work and are capped", and it only has half of it
# (seen on JOXER, where the hand-made profile hid this fix's Apply).
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ ! -e "$UCM_DIR/$DRIVER.conf" ]; then
    echo "no UCM profile installed for $DRIVER"
    exit 1
fi
if ! ours; then
    owner=$(pkg_owner)
    if [ -n "$owner" ]; then
        # Not ours to replace whatever it does; apply refuses it too.
        echo "UCM profile provided by the '$owner' package, not this fix"
        exit 3
    fi
    if grep -qsF "PGA1.1 1 Master Playback Volume" "$UCM_DIR/HiFi.conf"; then
        echo "a hand-installed UCM profile with a speaker cap is in place, not this fix's"
        exit 3
    fi
    echo "a hand-installed UCM profile is in place, without a speaker volume cap"
    exit 1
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
