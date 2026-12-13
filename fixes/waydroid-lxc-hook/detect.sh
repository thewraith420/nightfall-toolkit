#!/bin/bash
set -uo pipefail
# Overridable so this can be driven fixture-only (see tests/) - defaults are
# the real paths, unchanged.
CONFIGS="${WAYDROID_LXC_CONFIGS:-/usr/lib/waydroid/data/configs/config_base /var/lib/waydroid/lxc/waydroid/config}"

# Matches only the broken ",ro," form this fix briefly shipped (c6f3110,
# fixed 2026-10-01: a read-only bind makes Android's first-stage init abort
# with EROFS on its fatal chmod("/proc/cmdline", 0440), killing the
# container on every boot - see apply.sh). A config carrying it needs this
# fix just as much as one with no containment line at all; it must not read
# as "already applied" just because a healthy-looking line is present.
is_broken_ro_mount() { grep -qE 'proc/cmdline[[:space:]]+none[[:space:]]+bind,ro,' "$1" 2>/dev/null; }

FIXER_REPO="${FIXER_REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
. "$FIXER_REPO/lib/orig-backup.sh"

# Read for its mode only, never its contents: already unreadable to normal
# users means Android has changed it this boot (see fix.yaml).
PROC_CMDLINE="${PROC_CMDLINE:-/proc/cmdline}"

FOUND=0
REPLACED=0
HOOK=""; RO=""; OPEN=""
for f in $CONFIGS; do
    [ -f "$f" ] || continue
    orig_replaced "$f" && ! grep -qF "proc/cmdline" "$f" 2>/dev/null && REPLACED=1
    if grep -q "^lxc.hook.post-stop *= */dev/null" "$f" 2>/dev/null; then
        HOOK+=" $f"; FOUND=1
    fi
    if is_broken_ro_mount "$f"; then
        RO+=" $f"; FOUND=1
    elif ! grep -qF "proc/cmdline" "$f" 2>/dev/null; then
        OPEN+=" $f"; FOUND=1
    fi
done
if [ "$FOUND" = 1 ]; then
    # The GUI shows only the first line: lead with the cause when it is known,
    # then what the user would notice.
    [ "$REPLACED" = 1 ] && echo "a waydroid update replaced the patched config; apply again"
    if [ -n "$OPEN" ]; then
        m=$(stat -c '%a' "$PROC_CMDLINE" 2>/dev/null)
        if [ -n "$m" ] && [ $(( 8#$m & 4 )) = 0 ]; then
            echo "the host's /proc/cmdline is mode $m now, unreadable to normal users: Android in Waydroid changed it this boot"
        fi
    fi
    [ -n "$HOOK" ] && echo "Waydroid cannot start again after it stops: post-stop is /dev/null in$HOOK"
    [ -n "$RO" ] && echo "the read-only /proc/cmdline mount stops the container booting at all, needs migrating:$RO"
    [ -n "$OPEN" ] && echo "when Waydroid starts, Android can make the host's /proc/cmdline unreadable to normal users until reboot; no private copy is bound over it in$OPEN"
    exit 0
fi
# waydroid absent entirely?
set -- $CONFIGS
[ -f "$1" ] || exit 1
exit 1
