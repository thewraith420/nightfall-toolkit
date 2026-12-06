#!/bin/bash
# exit 0 = needed, 1 = not needed / not applicable, 2 = cannot tell
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

has_hardware || exit 1
idx=$(card_index)
if [ -z "$idx" ]; then
    # No sof-rt5682 card at all is a different problem (driver or firmware),
    # not one a UCM profile can fix.
    echo "MAX98360A + RT5682 present, but no sof-rt5682 sound card is loaded"
    exit 2
fi

if [ -e "$UCM_DIR" ]; then
    owner=$(pkg_owner)
    [ -n "$owner" ] && { echo "a UCM profile for $DRIVER is provided by the '$owner' package"; exit 1; }
    if ours; then
        current && exit 1
        echo "an older version of this fix's profile is installed; re-apply to update it"
        exit 0
    fi
    echo "a hand-installed UCM profile is in $UCM_DIR. Applying replaces it with the"
    echo "managed one (kept as a backup), which also caps speaker volume at -2 dB."
    exit 0
fi

echo "no UCM profile for $DRIVER: PipeWire shows only \"Dummy Output\", no speakers or mic"
exit 0
