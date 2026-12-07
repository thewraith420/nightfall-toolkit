#!/bin/bash
# Shared by detect/verify/apply/revert. Paths overridable for tests.
WP_CONF_D="${WP_CONF_D:-${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d}"
DROPIN="$WP_CONF_D/51-sof-no-proaudio-probe.conf"
DROPIN_BAK="$DROPIN.chromebook-fixer.orig"
MARKER="Installed by nightfall-toolkit (audio-sof-no-proaudio-probe)"
SOF_PCI_DRIVERS="${SOF_PCI_DRIVERS:-/sys/bus/pci/drivers}"
JOURNALCTL="${JOURNALCTL:-journalctl}"
ERROR_RE='sof_ipc3_pcm_hw_params: .*ipc failed|ipc tx error for .*: -22'

# A card driven by Intel SOF: the sof-audio-pci-* driver bound to a device.
have_sof() {
    local d
    for d in "$SOF_PCI_DRIVERS"/sof-audio-pci-*/0000:*; do
        [ -e "$d" ] && return 0
    done
    return 1
}

ours() { grep -qsF "$MARKER" "$DROPIN"; }

# Some other drop-in already disables Pro Audio for an ALSA card.
foreign_rule() {
    local f
    for f in "$WP_CONF_D"/*.conf; do
        [ -f "$f" ] || continue
        [ "$f" = "$DROPIN" ] && ours && continue
        grep -qs 'api.acp.disable-pro-audio *= *true' "$f" && { echo "$f"; return 0; }
    done
    return 1
}

restart_wireplumber() {
    [ -n "${FIXER_NO_WP_RESTART:-}" ] && return 0
    if systemctl --user try-restart wireplumber.service 2>/dev/null; then
        echo "restarted WirePlumber"
    else
        echo "could not restart WirePlumber from here; it takes effect at the next login"
    fi
}
