#!/bin/bash
# fixes/audio-sof-rt5682-ucm against fixtures: a fake /proc/asound/cards and
# /proc/asound/pcm, a stub amixer listing the card's controls, a scratch
# ucm2/conf.d, stub dpkg and alsaucm, and FIXER_SUDO=env. Nothing touches the
# real system. The WirePlumber rule goes to a scratch directory too.
#
# What it guards: the profile goes only onto a card that has every device and
# control it uses (the condition, not a model name),
# never over a package's own profile, keeps a hand-installed one as a backup
# that revert restores, and always carries the speaker cap - the MAX98360A
# has no volume control of its own.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
F="$REPO/fixes/audio-sof-rt5682-ucm"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
expect() { local name="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local got=$?
    if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name  (want $want, got $got)"; fi; }
says()   { local name="$1" pat="$2"; shift 2; local out; out=$("$@" 2>&1)
    if grep -q -- "$pat" <<<"$out"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name  (no '$pat' in: $(head -c 300 <<<"$out"))"; fi; }

mkdir -p "$T/bin"
# dpkg -S: owner from $T/owner if that file exists, else "no path found".
cat > "$T/bin/dpkg" <<STUB
#!/bin/sh
[ -s "$T/owner" ] && { echo "\$(cat "$T/owner"): \$2"; exit 0; }
echo "dpkg-query: no path found matching pattern \$2" >&2; exit 1
STUB
# alsaucm: lists devices only when the installed HiFi.conf names a Speaker.
cat > "$T/bin/alsaucm" <<STUB
#!/bin/sh
grep -q 'SectionDevice."Speaker"' "$T/conf.d/sof-rt5682/HiFi.conf" 2>/dev/null || { echo "failed to import" >&2; exit 1; }
echo "  0: Speaker"; echo "  1: Headphones"
STUB
# amixer -c N controls: the fixture card's control list.
cat > "$T/bin/amixer" <<STUB
#!/bin/sh
cat "$T/controls"
STUB
chmod +x "$T/bin/"*

# A card that fits: JOXER's PCM layout and every control the profile names.
fits_card() {
    printf '%s\n' '00-00: Speakers (*) :  : playback 1' '00-01: Headset (*) :  : playback 1 : capture 1' \
        '00-02: HDMI1 (*) :  : playback 1' '00-03: HDMI2 (*) :  : playback 1' '00-04: HDMI3 (*) :  : playback 1' \
        '00-05: HDMI4 (*) :  : playback 1' '00-99: DMIC (*) :  : capture 1' > "$T/pcm"
    { grep -oE "cset \"name='[^']+'" "$F/ucm/HiFi.conf" | sed -E "s/.*name='([^']+)'/\1/"
      sed -nE 's/.*JackControl "([^"]+)".*/\1/p' "$F/ucm/HiFi.conf"; } | sort -u \
        | awk '{ printf "numid=%d,iface=MIXER,name='"'"'%s'"'"'\n", NR, $0 }' > "$T/controls"
}

reset() {   # reset <card fits yes|no> <card loaded yes|no>
    rm -rf "$T/conf.d" "$T/owner" "$T/cards" "$T/wp"; mkdir -p "$T/conf.d"
    fits_card
    # "no": a sof-rt5682 card with another amp - no speaker PGA1.1, no DMIC on 99.
    if [ "$1" = no ]; then
        sed -i '/PGA1.1/d' "$T/controls"; sed -i '/^00-99/d' "$T/pcm"
    fi
    if [ "$2" = yes ]; then
        printf ' 0 [sofrt5682      ]: sof-rt5682 - sof-rt5682\n                      HP-Joxer-rev3\n' > "$T/cards"
    else : > "$T/cards"; fi
}
run() { local s="$1"; shift
    env ASOUND_CARDS="$T/cards" ASOUND_PCM="$T/pcm" AMIXER="$T/bin/amixer" UCM_CONF_D="$T/conf.d" \
        WP_CONF_D="$T/wp" DPKG="$T/bin/dpkg" ALSAUCM="$T/bin/alsaucm" FIXER_SUDO=env FIXER_NO_PW_RESTART=1 \
        FIX_DIR="$F" "$@" "$F/$s.sh"; }
hand() { mkdir -p "$T/conf.d/sof-rt5682"; printf 'Syntax 4\n' > "$T/conf.d/sof-rt5682/sof-rt5682.conf"
         printf 'SectionDevice."Speaker" {}\n' > "$T/conf.d/sof-rt5682/HiFi.conf"; }

echo "=== detect ==="
reset no yes;  expect "card the profile does not fit: not offered" 1 run detect
reset no yes;  says   "says what the card lacks"      "PGA1.1 1 Master Playback Volume" run detect
reset no yes;  says   "names the missing DMIC PCM"    "capture PCM 99" run detect
reset yes yes; sed -i '/Spk Switch/d' "$T/controls"
               expect "one control missing is enough to refuse" 1 run detect
reset yes yes; sed -i '/^00-01/s/ : capture 1//' "$T/pcm"
               expect "a PCM in the wrong direction refuses"    1 run detect
reset yes no;  expect "no sof-rt5682 card: not applicable"      1 run detect
reset yes yes; expect "amixer missing: cannot tell"             2 run detect AMIXER=/nonexistent/amixer
reset yes yes; expect "no profile: needed"                      0 run detect
reset yes yes; says   "no profile: says Dummy Output"   "Dummy Output" run detect
reset yes yes; hand; echo alsa-ucm-conf > "$T/owner"
               expect "package owns it: not needed"             1 run detect
reset yes yes; hand; expect "hand-installed: offered"           0 run detect
reset yes yes; hand; printf "cset \"name='PGA1.1 1 Master Playback Volume' 31\"\n" >> "$T/conf.d/sof-rt5682/HiFi.conf"
               expect "hand-installed with a cap: not needed"   1 run detect
reset yes yes; run apply >/dev/null 2>&1
               expect "after apply: not needed"                 1 run detect
reset yes yes; run apply >/dev/null 2>&1; echo '# old' >> "$T/conf.d/sof-rt5682/HiFi.conf"
               expect "outdated own profile: needed"            0 run detect
reset yes yes; run apply >/dev/null 2>&1; rm "$T/wp/52-nightfall-sof-rt5682-mic.conf"
               expect "install from before the mic fix: needed" 0 run detect

echo "=== apply ==="
reset no yes;  expect "refuses a card the profile does not fit" 1 run apply
reset no yes;  run apply >/dev/null 2>&1; [ -e "$T/conf.d/sof-rt5682" ] && { fail=$((fail+1)); echo "FAIL  installed on a card it does not fit"; } || pass=$((pass+1))
reset yes no;  expect "refuses with no card loaded"             1 run apply
reset yes yes; hand; echo alsa-ucm-conf > "$T/owner"
               expect "refuses a package's profile"             1 run apply
grep -q '{}' "$T/conf.d/sof-rt5682/HiFi.conf" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  package profile was touched"; }
reset yes yes; expect "installs"                                0 run apply
cmp -s "$F/ucm/HiFi.conf" "$T/conf.d/sof-rt5682/HiFi.conf" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  HiFi.conf not installed"; }
cmp -s "$F/ucm/sof-rt5682.conf" "$T/conf.d/sof-rt5682/sof-rt5682.conf" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  sof-rt5682.conf not installed"; }
cmp -s "$F/wireplumber/52-nightfall-sof-rt5682-mic.conf" "$T/wp/52-nightfall-sof-rt5682-mic.conf" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  WirePlumber rule not installed"; }
reset yes yes; mkdir -p "$T/wp"; echo mine > "$T/wp/52-nightfall-sof-rt5682-mic.conf"; run apply >/dev/null 2>&1
grep -qx mine "$T/wp/52-nightfall-sof-rt5682-mic.conf.chromebook-fixer.orig" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  a WirePlumber file that was not ours was not kept"; }
cmp -s "$F/wireplumber/52-nightfall-sof-rt5682-mic.conf" "$T/wp/52-nightfall-sof-rt5682-mic.conf" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  WirePlumber rule not installed over a foreign file"; }
run revert >/dev/null 2>&1
grep -qx mine "$T/wp/52-nightfall-sof-rt5682-mic.conf" && [ ! -e "$T/wp/52-nightfall-sof-rt5682-mic.conf.chromebook-fixer.orig" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  revert did not restore the foreign WirePlumber file"; }
reset yes yes; hand; run apply >/dev/null 2>&1
[ -f "$T/conf.d/sof-rt5682.chromebook-fixer.orig/HiFi.conf" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  hand-installed profile not backed up"; }
# A second hand-made profile, then apply again: the first backup must survive.
rm -rf "$T/conf.d/sof-rt5682"; mkdir -p "$T/conf.d/sof-rt5682"
printf 'second\n' > "$T/conf.d/sof-rt5682/sof-rt5682.conf"; printf 'second\n' > "$T/conf.d/sof-rt5682/HiFi.conf"
run apply >/dev/null 2>&1
grep -q '{}' "$T/conf.d/sof-rt5682.chromebook-fixer.orig/HiFi.conf" \
    && [ "$(ls "$T/conf.d/sof-rt5682.chromebook-fixer.orig")" = "$(printf 'HiFi.conf\nsof-rt5682.conf')" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  second apply replaced the backup"; }

echo "=== speaker cap ==="
# Both places: when the verb starts and when the speaker is enabled.
c=$(grep -c "cset \"name='PGA1.1 1 Master Playback Volume' 31\"" "$F/ucm/HiFi.conf")
[ "$c" = 2 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  speaker cap set $c times, want 2"; }
awk '/SectionDevice."Speaker"/,/^}/' "$F/ucm/HiFi.conf" | grep -q "PGA1.1 1 Master Playback Volume' 31" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  Speaker EnableSequence lacks the cap"; }
awk '/SectionDevice."Speaker"/,/^}/' "$F/ucm/HiFi.conf" | grep -q PlaybackMixerElem \
    && { fail=$((fail+1)); echo "FAIL  Speaker has a PlaybackMixerElem: PipeWire would drive the capped PGA back to 0 dB"; } || pass=$((pass+1))

echo "=== internal mic ==="
mic=$(awk '/SectionDevice."Mic"/,/^}/' "$F/ucm/HiFi.conf")
dm=$(awk '/pcm.nightfall_dmic/,/^}/' "$F/ucm/HiFi.conf")
# hw:N,99 opens only as 4 channels: the slave must ask for exactly that.
grep -q 'pcm "hw:${CardId},99"' <<<"$dm" && grep -qE '^\s*channels 4$' <<<"$dm" && grep -q 'format S32_LE' <<<"$dm" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  DMIC slave is not hw:N,99 as 4ch S32_LE"; }
grep -q 'CapturePCM "nightfall_dmic"' <<<"$mic" && grep -q 'CaptureChannels 2' <<<"$mic" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  Mic does not open the 2-channel nightfall_dmic"; }
# Only channels 1-2 (0-1) carry microphones; 3-4 are constant DC.
[ "$(grep -oE 'ttable\.[0-9]+\.[0-9]+' <<<"$dm" | sort | tr '\n' ' ')" = "ttable.0.0 ttable.1.1 " ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  DMIC route reads more than channels 1-2"; }
# 15 dB, give or take a little: 5.62 = 10^(15/20).
awk '/ttable\.[01]\.[01]/ { g=$2; if (g < 5.3 || g > 6.0) bad=1; n++ } END { exit (n == 2 && !bad) ? 0 : 1 }' <<<"$dm" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  DMIC gain is not about +15 dB"; }
# The PCM-fit check still requires capture PCM 99 through the slave line.
reset yes yes; sed -i '/^00-99/d' "$T/pcm"
               says   "fit check still requires PCM 99"  "capture PCM 99" run detect
wp="$F/wireplumber/52-nightfall-sof-rt5682-mic.conf"
grep -q 'api.alsa.card.name = "sof-rt5682"' "$wp" && grep -q 'node.name = "~alsa_input.\*HiFi__Mic__source"' "$wp" \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  WirePlumber rule does not match this card's Mic node"; }
# Above every sink (speaker 1000), below the headset mic (1728).
p=$(sed -nE 's/^\s*priority.session = ([0-9]+)$/\1/p' "$wp")
[ -n "$p" ] && [ "$p" -gt 1009 ] && [ "$p" -lt 1728 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  Mic priority '$p' not between the sinks and the headset mic"; }
grep -q "Installed by nightfall-toolkit (audio-sof-rt5682-ucm)" "$wp" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  WirePlumber rule lacks the marker"; }

echo "=== verify ==="
reset yes yes; expect "nothing installed: 1"                    1 run verify
# A hand-made profile without the cap must NOT be 3: status() would call it
# "ok", skip detect, and hide Apply - which is what happened on JOXER.
reset yes yes; hand; expect "hand-installed, no cap: 1"         1 run verify
reset yes yes; hand; printf "cset \"name='PGA1.1 1 Master Playback Volume' 31\"\n" >> "$T/conf.d/sof-rt5682/HiFi.conf"
               expect "hand-installed with a cap: 3"            3 run verify
reset yes yes; hand; echo alsa-ucm-conf > "$T/owner"; expect "package: 3" 3 run verify
reset yes yes; run apply >/dev/null 2>&1; expect "applied: 0"   0 run verify
reset yes yes; run apply >/dev/null 2>&1; sed -i 's/SectionDevice."Speaker"/SectionDevice."Spk"/' "$T/conf.d/sof-rt5682/HiFi.conf"
               expect "changed since apply: 1"                  1 run verify
reset yes yes; run apply >/dev/null 2>&1; rm "$T/wp/52-nightfall-sof-rt5682-mic.conf"
               expect "WirePlumber rule missing: 1"             1 run verify
reset yes yes; run apply >/dev/null 2>&1; : > "$T/cards"; expect "card not loaded: still 0" 0 run verify

echo "=== revert ==="
reset yes yes; run apply >/dev/null 2>&1; expect "revert"       0 run revert
[ -e "$T/conf.d/sof-rt5682" ] && { fail=$((fail+1)); echo "FAIL  revert left the profile"; } || pass=$((pass+1))
[ -e "$T/wp/52-nightfall-sof-rt5682-mic.conf" ] && { fail=$((fail+1)); echo "FAIL  revert left the WirePlumber rule"; } || pass=$((pass+1))
reset yes yes; hand; run apply >/dev/null 2>&1; run revert >/dev/null 2>&1
grep -q '{}' "$T/conf.d/sof-rt5682/HiFi.conf" && [ ! -e "$T/conf.d/sof-rt5682.chromebook-fixer.orig" ] \
    && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  revert did not restore the hand-installed profile"; }
reset yes yes; hand; run revert >/dev/null 2>&1
[ -f "$T/conf.d/sof-rt5682/HiFi.conf" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  revert removed a profile that was not ours"; }

echo "=== status (lib/registry.py) ==="
st() {  # st <expected state>
    reset yes yes; hand
    got=$(ASOUND_CARDS="$T/cards" ASOUND_PCM="$T/pcm" AMIXER="$T/bin/amixer" UCM_CONF_D="$T/conf.d" WP_CONF_D="$T/wp" DPKG="$T/bin/dpkg" \
          ALSAUCM="$T/bin/alsaucm" python3 -c "
import sys; sys.path.insert(0, '$REPO/lib')
from pathlib import Path
from registry import Fix
print(Fix.load(Path('$F')).status()[0])")
    [ "$got" = "$1" ]
}
expect "hand-installed profile: status is needed, so Apply is offered" 0 st needed

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
