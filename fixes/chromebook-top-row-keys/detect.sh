#!/bin/bash
# exit 0 = needed, 1 = not needed / not applicable
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

pm=$(physmap) || exit 1          # not a ChromeOS top-row keyboard
problems=""
case "$(lock_key_state)" in
    sleep) problems+="the lock key sends Sleep, so pressing it suspends the machine"$'\n' ;;
    wrong) problems+="the lock key does nothing: it sends KEY_$(lock_key_value | tr a-z A-Z), and GNOME's Lock Screen binding only matches KEY_$(lock_target | tr a-z A-Z) on this system"$'\n' ;;
esac
while read -r s k a; do
    [ -n "$s" ] || continue
    case "$a" in
        XF86FullScreen) problems+="the fullscreen key does nothing (no GNOME binding)"$'\n' ;;
        XF86LaunchA)    problems+="the overview key does nothing (no GNOME binding)"$'\n' ;;
    esac
done < <(missing_bindings "$pm")
[ -n "$problems" ] || exit 1
printf '%s' "$problems"
exit 0
