#!/bin/bash
# fixes/lid-closed-touch-wake against fixtures: fake I2C devices with
# power/wakeup and input properties, a fake ACPI lid state, the hook run
# directly with pre/post. FIXER_SUDO=env; nothing touches the real system.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
F="$REPO/fixes/lid-closed-touch-wake"
H="$F/nightfall-lid-wake"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
expect() { local name="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local got=$?
    if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name  (want $want, got $got)"; fi; }
check() { local name="$1"; shift; if "$@"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name"; fi; }

dev() {   # dev <name> <wakeup|-> <properties> <input name> [hid]: one I2C device
    local d="$T/i2c/$1" in
    mkdir -p "$d/power"; [ "$2" != - ] && echo "$2" > "$d/power/wakeup"
    if [ "${5:-}" = hid ]; then in="$d/0018:27C6:0EC2.0001/input/input5"; else in="$d/input/input9"; fi
    mkdir -p "$in"; echo "$3" > "$in/properties"; echo "$4" > "$in/name"
}
reset() {   # reset <lid open|closed|none>
    rm -rf "$T/i2c" "$T/lid" "$T/hooks" "$T/state"; mkdir -p "$T/i2c" "$T/hooks"
    [ "$1" != none ] && { mkdir -p "$T/lid/LID0"; echo "state:      $1" > "$T/lid/LID0/state"; }
    dev "i2c-ELAN0000:00" enabled 5 "Elan Touchpad"                  # touchpad: POINTER|BUTTONPAD
    dev "i2c-GDIX0000:00" -       2 "GDIX0000:00 27C6:0EC2" hid      # touchscreen, no wake switch
    dev "i2c-RTL5682:00"  enabled 0 "sof-rt5682 Headset Jack"         # not touch
}
E() { env I2C_DEVICES="$T/i2c" LID_STATE_GLOB="$T/lid/*/state" LID_WAKE_STATE="$T/state" \
          HOOK_DIR="$T/hooks" FIXER_SUDO=env FIX_DIR="$F" "$@"; }
wake() { cat "$T/i2c/$1/power/wakeup"; }

echo "=== hook ==="
reset closed
check "list finds the touchpad, not the codec"        [ "$(E sh "$H" list | xargs -n1 basename | tr '\n' ' ')" = "i2c-ELAN0000:00 " ]
dev "i2c-GDIX0000:00" enabled 2 "GDIX0000:00 27C6:0EC2" hid
check "list finds an i2c-hid touchscreen too"         E sh "$H" list | grep -q GDIX
E sh "$H" pre suspend
check "lid closed: touchpad wake off before sleep"    [ "$(wake i2c-ELAN0000:00)" = disabled ]
check "lid closed: touchscreen wake off too"          [ "$(wake i2c-GDIX0000:00)" = disabled ]
check "lid closed: the codec is left alone"           [ "$(wake i2c-RTL5682:00)" = enabled ]
E sh "$H" post suspend
check "after wake: touchpad wake restored"            [ "$(wake i2c-ELAN0000:00)" = enabled ]
check "after wake: no state left behind"              [ ! -e "$T/state" ]
reset open; E sh "$H" pre suspend
check "lid open: nothing changes"                     [ "$(wake i2c-ELAN0000:00)" = enabled ]
reset closed; echo disabled > "$T/i2c/i2c-ELAN0000:00/power/wakeup"
E sh "$H" pre suspend; E sh "$H" post suspend
check "a wake already off stays off after resume"     [ "$(wake i2c-ELAN0000:00)" = disabled ]

echo "=== detect ==="
reset open;   expect "touchpad can wake, lid present: needed"   0 E "$F/detect.sh"
reset none;   expect "no lid: not applicable"                   1 E "$F/detect.sh"
reset open;   echo disabled > "$T/i2c/i2c-ELAN0000:00/power/wakeup"
              expect "touchpad already can't wake: not needed"  1 E "$F/detect.sh"
reset open;   E "$F/apply.sh" >/dev/null 2>&1
              expect "hook installed: not needed"               1 E "$F/detect.sh"
reset open;   out=$(E "$F/detect.sh"); check "names the device" grep -q "Elan Touchpad" <<<"$out"

echo "=== apply / verify / revert ==="
reset open;   expect "verify before apply: 1"                   1 E "$F/verify.sh"
              expect "apply"                                    0 E "$F/apply.sh"
check "hook installed and executable"                 [ -x "$T/hooks/nightfall-lid-wake" ]
              expect "verify after apply: 0"                    0 E "$F/verify.sh"
              expect "revert"                                   0 E "$F/revert.sh"
check "revert removed the hook"                       [ ! -e "$T/hooks/nightfall-lid-wake" ]
reset open;   echo disabled > "$T/i2c/i2c-ELAN0000:00/power/wakeup"
              expect "a udev rule already turned it off: verify 3" 3 E "$F/verify.sh"
reset open;   echo "someone else's hook" > "$T/hooks/nightfall-lid-wake"; E "$F/revert.sh" >/dev/null 2>&1
check "revert leaves a hook it did not install"       [ -e "$T/hooks/nightfall-lid-wake" ]

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
