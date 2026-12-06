#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -uo pipefail
RULES="${RULES:-/etc/udev/rules.d/60-chromebook-backlight.rules}"
[ -e "$RULES" ] && exit 1

BACKLIGHT_SYS="${BACKLIGHT_SYS:-/sys/class/backlight}"
ls "$BACKLIGHT_SYS"/*/brightness >/dev/null 2>&1 || exit 1

# Can the user already write it, by any means (logind ACL, group, or a rule)?
for b in "$BACKLIGHT_SYS"/*/brightness; do
    [ -w "$b" ] && exit 1
done

# Not writable is only a problem where nothing writes it for the user. systemd
# 243+ lets a session set its own backlight through logind
# (Session.SetBrightness), which is what GNOME's brightness keys and slider
# use - no file permission needed. Where that exists, the desktop works and
# this fix has nothing to add.
BUSCTL="${BUSCTL:-busctl}"
if "$BUSCTL" introspect org.freedesktop.login1 /org/freedesktop/login1/session/auto \
        org.freedesktop.login1.Session 2>/dev/null | grep -q '^\.SetBrightness '; then
    echo "the desktop sets brightness through logind; no write permission needed"
    exit 1
fi

echo "brightness is not writable by this user and logind cannot set it; only root can change the screen"
exit 0
