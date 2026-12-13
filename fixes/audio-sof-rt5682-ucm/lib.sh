#!/bin/bash
# Shared by detect/verify/apply/revert. Every path is overridable so the tests
# can run against fixtures; the defaults are the real system.
FIX_DIR="${FIX_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
UCM_CONF_D="${UCM_CONF_D:-/usr/share/alsa/ucm2/conf.d}"
ASOUND_CARDS="${ASOUND_CARDS:-/proc/asound/cards}"
ASOUND_PCM="${ASOUND_PCM:-/proc/asound/pcm}"
AMIXER="${AMIXER:-amixer}"
DPKG="${DPKG:-dpkg}"
ALSAUCM="${ALSAUCM:-alsaucm}"
DRIVER=sof-rt5682
UCM_DIR="$UCM_CONF_D/$DRIVER"
UCM_SRC="$FIX_DIR/ucm"
UCM_BAK="$UCM_DIR.chromebook-fixer.orig"
MARKER="Installed by nightfall-toolkit (audio-sof-rt5682-ucm)"
# The rule that makes the internal mic the default input (see the file). It
# goes in /etc, read by every user's WirePlumber, not a package's directory.
WP_CONF_D="${WP_CONF_D:-/etc/wireplumber/wireplumber.conf.d}"
WP_NAME=52-nightfall-sof-rt5682-mic.conf
WP_SRC="$FIX_DIR/wireplumber/$WP_NAME"
WP_DST="$WP_CONF_D/$WP_NAME"
WP_BAK="$WP_DST.chromebook-fixer.orig"

# Index of the sof-rt5682 card, from lines like
#  " 0 [sofrt5682      ]: sof-rt5682 - sof-rt5682"
card_index() {
    sed -nE 's/^ *([0-9]+) \[[^]]*\]: sof-rt5682 - .*/\1/p' "$ASOUND_CARDS" 2>/dev/null | head -1
}

# Does the loaded card have everything the profile uses? This is the gate,
# rather than a model name: the profile and its speaker cap are right for a
# card exactly when every PCM device and mixer control it names is there. A
# sof-rt5682 card with a different amp or codec (the same machine driver also
# serves RT1011/RT1015 amps and the older RT5682) has a different PCM layout
# or different controls, and fails this. Prints what is missing.
#   $1 = card index. Returns 0 fits, 1 does not fit, 2 cannot tell.
profile_fits() {
    local idx="$1" ctl missing="" n dir name cc
    command -v "$AMIXER" >/dev/null 2>&1 || { echo "amixer is not installed (alsa-utils)"; return 2; }
    ctl=$("$AMIXER" -c "$idx" controls 2>/dev/null) || { echo "cannot read card $idx's mixer controls"; return 2; }
    cc=$(printf '%02d' "$idx")
    # PCM devices, with the direction each is used in. A device's own value
    # names its PCM; the internal mic's comes through a PCM the profile
    # defines itself, whose slave line ends "# CapturePCM".
    while read -r dir n; do
        grep -qE "^$cc-$(printf '%02d' "$n"): .*: $dir " "$ASOUND_PCM" 2>/dev/null \
            || missing="$missing $dir PCM $n,"
    done < <(sed -nE -e 's/.*(Playback|Capture)PCM "hw:\$\{CardId\},([0-9]+)".*/\1 \2/p' \
                     -e 's/.*pcm "hw:\$\{CardId\},([0-9]+)".*# *(Playback|Capture)PCM.*/\2 \1/p' "$UCM_SRC/HiFi.conf" \
             | tr 'PC' 'pc' | sort -u)
    # Controls set by name, and the jack detectors.
    while IFS= read -r name; do
        grep -qF "name='$name'" <<<"$ctl" || missing="$missing '$name',"
    done < <({ grep -oE "cset \"name='[^']+'" "$UCM_SRC/HiFi.conf" | sed -E "s/.*name='([^']+)'/\1/"
               sed -nE 's/.*JackControl "([^"]+)".*/\1/p' "$UCM_SRC/HiFi.conf"; } | sort -u)
    [ -z "$missing" ] && return 0
    echo "this card lacks:${missing%,}"
    return 1
}

# Package that owns the UCM directory, if any. A future alsa-ucm-conf shipping
# conf.d/sof-rt5682 would silently overwrite our unowned files on upgrade, so
# once a package owns it this fix stands down rather than competing.
pkg_owner() {
    { "$DPKG" -S "$UCM_DIR" 2>/dev/null || true; } | head -1 | cut -d: -f1
}

ours() { grep -qsF "$MARKER" "$UCM_DIR/$DRIVER.conf"; }

# A profile that is not ours but already caps the speaker gain.
foreign_capped() { grep -qsF "PGA1.1 1 Master Playback Volume" "$UCM_DIR/HiFi.conf"; }

# The installed files are exactly the ones this checkout ships. An install
# from before the mic fix has neither the WirePlumber rule nor the 2-channel
# mic, so it reads as out of date and detect offers the update.
current() {
    cmp -s "$UCM_SRC/$DRIVER.conf" "$UCM_DIR/$DRIVER.conf" \
        && cmp -s "$UCM_SRC/HiFi.conf" "$UCM_DIR/HiFi.conf" \
        && cmp -s "$WP_SRC" "$WP_DST"
}

wp_ours() { grep -qsF "$MARKER" "$WP_DST"; }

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
