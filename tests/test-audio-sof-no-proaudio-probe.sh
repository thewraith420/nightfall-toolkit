#!/bin/bash
# fixes/audio-sof-no-proaudio-probe against fixtures: a fake SOF PCI driver
# dir, stub journalctl/systemctl, a scratch WirePlumber conf.d. User-level
# fix, so no sudo is involved at all.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
F="$REPO/fixes/audio-sof-no-proaudio-probe"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
expect() { local name="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local got=$?
    if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name  (want $want, got $got)"; fi; }
mkdir -p "$T/bin"
# journalctl: prints $T/journal; "unreadable" makes it print nothing.
cat > "$T/bin/journalctl" <<STUB
#!/bin/sh
[ -e "$T/unreadable" ] && exit 0
cat "$T/journal" 2>/dev/null
STUB
printf '#!/bin/sh\nexit 0\n' > "$T/bin/systemctl"
chmod +x "$T/bin/"*

reset() {   # reset <sof yes|no>
    rm -rf "$T/drivers" "$T/conf.d" "$T/unreadable"; mkdir -p "$T/drivers/snd_hda_intel/0000:00:1f.3"
    [ "$1" = yes ] && mkdir -p "$T/drivers/sof-audio-pci-intel-tgl/0000:00:1f.3"
    printf 'Dec 06 18:40:01 h kernel: Linux version 7.3.5\n' > "$T/journal"
}
spam() { cat >> "$T/journal" <<'L'
Dec 06 18:42:47 h kernel: sof-audio-pci-intel-tgl 0000:00:1f.3: sof_ipc3_pcm_hw_params: pcm7 (Bluetooth), dir 0: STREAM_PCM_PARAMS ipc failed for stream_tag 1
Dec 06 18:42:47 h kernel: sof-audio-pci-intel-tgl 0000:00:1f.3: ipc tx error for 0x60010000 (msg/reply size: 108/20): -22
L
}
run() { local s="$1"; shift
    env PATH="$T/bin:$PATH" SOF_PCI_DRIVERS="$T/drivers" WP_CONF_D="$T/conf.d" JOURNALCTL="$T/bin/journalctl" \
        FIXER_NO_WP_RESTART=1 "$@" "$F/$s.sh"; }

echo "=== detect ==="
reset no;  spam; expect "no SOF card: not applicable"            1 run detect
reset yes;       expect "SOF card, no errors: not needed"         1 run detect
reset yes; spam; expect "SOF card with ipc errors: available (4)" 4 run detect
reset yes; spam; touch "$T/unreadable"
                 expect "journal unreadable: cannot tell"         2 run detect
reset yes; spam; run apply >/dev/null 2>&1
                 expect "after apply: not needed"                 1 run detect
reset yes; spam; mkdir -p "$T/conf.d"; printf 'monitor.alsa.rules = [ { actions = { update-props = { api.acp.disable-pro-audio = true } } } ]\n' > "$T/conf.d/60-mine.conf"
                 expect "someone else's rule: not needed"         1 run detect

echo "=== apply / verify / revert ==="
reset yes; expect "verify before apply: 1"                        1 run verify
reset yes; expect "apply"                                         0 run apply
grep -q 'api.alsa.card.name = "~sof.\*"' "$T/conf.d/51-sof-no-proaudio-probe.conf" && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "FAIL  the rule does not match on the SOF card name"; }
# alsa.* props appear only after the rules run; a match on them silently does nothing.
grep -qE '^[^#]*alsa\.driver_name' "$T/conf.d/51-sof-no-proaudio-probe.conf" && { fail=$((fail+1)); echo "FAIL  the rule matches on alsa.driver_name, which WirePlumber does not have yet"; } || pass=$((pass+1))
grep -q 'platform' "$T/conf.d/51-sof-no-proaudio-probe.conf" && { fail=$((fail+1)); echo "FAIL  the rule matches any platform card"; } || pass=$((pass+1))
expect "verify after apply: 0"                                    0 run verify
reset yes; mkdir -p "$T/conf.d"; printf 'monitor.alsa.rules = [ { actions = { update-props = { api.acp.disable-pro-audio = true } } } ]\n' > "$T/conf.d/60-mine.conf"
expect "someone else's rule: verify 3"                            3 run verify
reset yes; mkdir -p "$T/conf.d"; echo "hand-made" > "$T/conf.d/51-sof-no-proaudio-probe.conf"
run apply >/dev/null 2>&1
[ "$(cat "$T/conf.d/51-sof-no-proaudio-probe.conf.chromebook-fixer.orig" 2>/dev/null)" = hand-made ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "FAIL  a same-named hand-made file was not kept"; }
expect "revert"                                                   0 run revert
[ "$(cat "$T/conf.d/51-sof-no-proaudio-probe.conf" 2>/dev/null)" = hand-made ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "FAIL  revert did not restore the hand-made file"; }
reset yes; mkdir -p "$T/conf.d"; echo "not ours" > "$T/conf.d/51-sof-no-proaudio-probe.conf"
run revert >/dev/null 2>&1
[ "$(cat "$T/conf.d/51-sof-no-proaudio-probe.conf")" = "not ours" ] && pass=$((pass+1)) \
    || { fail=$((fail+1)); echo "FAIL  revert removed a file it did not write"; }

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
