#!/bin/bash
# User-level only: no $SUDO anywhere.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

mkdir -p "$WP_CONF_D"
if [ -e "$DROPIN" ] && ! ours && [ ! -e "$DROPIN_BAK" ]; then
    mv "$DROPIN" "$DROPIN_BAK"     # not *.conf, so WirePlumber ignores it
    echo "kept the existing $DROPIN as $DROPIN_BAK"
fi
cat > "$DROPIN" <<CONF
# $MARKER.
# Revert removes this file.
#
# WirePlumber probes every card's Pro Audio profile at startup, which opens
# every PCM. On Intel SOF cards some are DSP back-ends the firmware cannot
# configure that way (Bluetooth, the 16 kHz keyword mic), and each attempt
# logs "ipc failed" / "ipc tx error -22" in the kernel log. Disabling Pro
# Audio on SOF cards only stops the probe. Matched on api.alsa.card.name, the
# card's short name from the udev step ("sof-rt5682", "sof-hda-dsp", ...).
# alsa.driver_name does not work here: the alsa.* props only appear after ACP
# opens the card, which is after these rules run (tested on JOXER).
monitor.alsa.rules = [
  {
    matches = [
      { api.alsa.card.name = "~sof.*" }
    ]
    actions = {
      update-props = {
        api.acp.disable-pro-audio = true
      }
    }
  }
]
CONF
echo "wrote $DROPIN"
restart_wireplumber
