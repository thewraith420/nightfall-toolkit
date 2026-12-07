#!/bin/bash
# exit 1 = not needed, 2 = cannot tell, 4 = available (log noise, not a fault)
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

have_sof || exit 1
ours && exit 1
if f=$(foreign_rule); then
    echo "Pro Audio probing is already disabled by $f"
    exit 1
fi

# Only errors since the user's WirePlumber last started: the boot journal
# keeps older lines (and GDM's own burst at the login screen) after a fix.
since=""
ts=$(systemctl --user show -p ActiveEnterTimestamp --value wireplumber.service 2>/dev/null || true)
[ -n "$ts" ] && s=$(date -d "$ts" +%s 2>/dev/null) && since="--since=@$s"
log=$("$JOURNALCTL" -k -b -q --no-pager $since 2>/dev/null) || {
    echo "cannot read the kernel journal (needs the adm or systemd-journal group)"; exit 2; }
if [ -z "$log" ] && ! "$JOURNALCTL" -k -b -q --no-pager -n 1 2>/dev/null | grep -q .; then
    echo "cannot read the kernel journal (needs the adm or systemd-journal group)"
    exit 2
fi
n=$(grep -cE "$ERROR_RE" <<<"$log")
if [ "$n" -gt 0 ]; then
    echo "$n SOF \"ipc failed\" kernel errors since WirePlumber started, from its Pro Audio probe"
    echo "(harmless to audio, but noise in the error log)"
    exit 4
fi
exit 1
