#!/bin/bash
# exit 0 = needed, 1 = not needed / not applicable, 2 = cannot tell
#
# Detects the condition, not a model: a sof-rt5682 card is loaded, nothing
# usable gives it a UCM profile, and the card has every device and control
# this profile uses (see profile_fits in lib.sh).
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

idx=$(card_index)
[ -n "$idx" ] || exit 1          # no sof-rt5682 card: nothing for this fix

if [ -e "$UCM_DIR" ]; then
    owner=$(pkg_owner)
    [ -n "$owner" ] && { echo "a UCM profile for $DRIVER is provided by the '$owner' package"; exit 1; }
    if ours; then
        current && exit 1
        why="an older version of this fix's profile is installed; re-apply to update it"
    elif foreign_capped; then
        echo "a hand-installed UCM profile with a speaker cap is already in place"
        exit 1
    else
        why="a hand-installed UCM profile without a speaker volume cap is in $UCM_DIR.
Applying replaces it with this fix's (the old one is kept as a backup)."
    fi
else
    why="no UCM profile for the $DRIVER card: PipeWire shows only \"Dummy Output\", no speakers or mic"
fi

out=$(profile_fits "$idx"); rc=$?
case $rc in
    0) ;;
    1) echo "$DRIVER card found, but this profile does not fit it: $out"; exit 1 ;;
    *) echo "$out"; exit 2 ;;
esac
echo "$why"
exit 0
