#!/bin/bash
# Shared by detect/verify/apply/revert. Every path is overridable so the tests
# can run against fixtures; the defaults are the real system.
FIX_DIR="${FIX_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
UCM_CONF_D="${UCM_CONF_D:-/usr/share/alsa/ucm2/conf.d}"
ASOUND_CARDS="${ASOUND_CARDS:-/proc/asound/cards}"
ACPI_DEVICES="${ACPI_DEVICES:-/sys/bus/acpi/devices}"
DPKG="${DPKG:-dpkg}"
ALSAUCM="${ALSAUCM:-alsaucm}"
DRIVER=sof-rt5682
UCM_DIR="$UCM_CONF_D/$DRIVER"
UCM_SRC="$FIX_DIR/ucm"
UCM_BAK="$UCM_DIR.chromebook-fixer.orig"
MARKER="Installed by nightfall-toolkit (audio-sof-rt5682-ucm)"

# The two amp/codec ACPI devices JOXER's sof-rt5682 machine driver binds.
has_hardware() {
    [ -e "$ACPI_DEVICES/MX98360A:00" ] && [ -e "$ACPI_DEVICES/RTL5682:00" ]
}

# Index of the sof-rt5682 card, from lines like
#  " 0 [sofrt5682      ]: sof-rt5682 - sof-rt5682"
card_index() {
    sed -nE 's/^ *([0-9]+) \[[^]]*\]: sof-rt5682 - .*/\1/p' "$ASOUND_CARDS" 2>/dev/null | head -1
}

# Package that owns the UCM directory, if any. A future alsa-ucm-conf shipping
# conf.d/sof-rt5682 would silently overwrite our unowned files on upgrade, so
# once a package owns it this fix stands down rather than competing.
pkg_owner() {
    { "$DPKG" -S "$UCM_DIR" 2>/dev/null || true; } | head -1 | cut -d: -f1
}

ours() { grep -qsF "$MARKER" "$UCM_DIR/$DRIVER.conf"; }

# The installed files are exactly the ones this checkout ships.
current() {
    cmp -s "$UCM_SRC/$DRIVER.conf" "$UCM_DIR/$DRIVER.conf" \
        && cmp -s "$UCM_SRC/HiFi.conf" "$UCM_DIR/HiFi.conf"
}

# Restart the user's PipeWire so it re-reads UCM; no reboot needed. Only the
# user's own session units, never as root.
restart_pipewire() {
    [ -n "${FIXER_NO_PW_RESTART:-}" ] && return 0
    if systemctl --user try-restart wireplumber.service pipewire.service pipewire-pulse.service 2>/dev/null; then
        echo "restarted PipeWire; the new outputs should appear in Settings > Sound"
    else
        echo "could not restart PipeWire from here; log out and back in to pick up the change"
    fi
}
