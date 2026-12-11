#!/bin/bash
# exit 0 = needed, 1 = not needed / not applicable
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

pm=$(physmap) || exit 1          # not a ChromeOS top-row keyboard
problems=""
lock_key_remapped || problems+="the lock key sends Sleep, so pressing it suspends the machine"$'\n'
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
