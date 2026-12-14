#!/bin/bash
# fixes/chromebook-top-row-keys against fixtures: a fake serio
# function_row_physmap, a scratch hwdb dir, and stub udevadm and gsettings
# that keep their state in files. FIXER_SUDO=env; nothing real is touched.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
F="$REPO/fixes/chromebook-top-row-keys"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
expect() { local name="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local got=$?
    if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name  (want $want, got $got)"; fi; }
check() { local name="$1"; shift; if "$@"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name"; fi; }
not_grep() { ! grep -q "$@"; }

mkdir -p "$T/bin"
# udevadm hwdb --test: any KEYBOARD_KEY_ line in the hwdb dir (or $T/upstream) matches.
# Both stubs log their calls to $T/calls, so the tests can see which one ran.
cat > "$T/bin/udevadm" <<STUB
#!/bin/sh
echo "udevadm \$*" >> "$T/calls"
case "\$1" in
  hwdb) case "\$2" in --test=*) cat "$T"/hwdb/*.hwdb "$T/upstream" 2>/dev/null | sed -n 's/^ *\\(KEYBOARD_KEY_[0-9a-f]*=.*\\)/\\1/p' ;; esac ;;
esac
exit 0
STUB
# systemd-hwdb query: the same answers as udevadm hwdb --test.
cat > "$T/bin/systemd-hwdb" <<STUB
#!/bin/sh
echo "systemd-hwdb \$*" >> "$T/calls"
case "\$1" in
  query) cat "$T"/hwdb/*.hwdb "$T/upstream" 2>/dev/null | sed -n 's/^ *\\(KEYBOARD_KEY_[0-9a-f]*=.*\\)/\\1/p' ;;
esac
exit 0
STUB
# gsettings get/set backed by files; "nognome" makes every get fail.
cat > "$T/bin/gsettings" <<STUB
#!/bin/sh
[ -e "$T/nognome" ] && exit 1
f="$T/gs/\$2.\$3"
case "\$1" in
  get) [ -f "\$f" ] && cat "\$f" || echo "@as []" ;;
  set) mkdir -p "$T/gs"; echo "\$4" > "\$f" ;;
esac
STUB
chmod +x "$T/bin/"*

reset() {   # reset <physmap>
    rm -rf "$T/serio" "$T/hwdb" "$T/gs" "$T/state" "$T/upstream" "$T/nognome" "$T/calls"
    mkdir -p "$T/serio/serio0" "$T/hwdb" "$T/gs"
    [ -n "$1" ] && echo "$1" > "$T/serio/serio0/function_row_physmap"
    echo "['<Super>s']" > "$T/gs/org.gnome.shell.keybindings.toggle-overview"
    echo "@as []" > "$T/gs/org.gnome.desktop.wm.keybindings.toggle-fullscreen"
    echo "dmi:bvncoreboot:svnGoogle:pnJoxer:" > "$T/dmi"
}
JOXER="EA E7 91 92 93 94 95 9E 9A 9B A0 AE B0"
E() { env PATH="$T/bin:$PATH" SERIO_DEVICES="$T/serio" DMI_MODALIAS="$T/dmi" HWDB_DIR="$T/hwdb" \
          UDEVADM="$T/bin/udevadm" SYSTEMD_HWDB="${SDHWDB:-$T/bin/systemd-hwdb}" SESSION_START="${SS:-9999999999}" GSETTINGS="$T/bin/gsettings" TOPROW_STATE="$T/state" FIXER_SUDO=env FIX_DIR="$F" "$@"; }
gs() { cat "$T/gs/$1.$2"; }

echo "=== detect ==="
reset "";      expect "no top-row keyboard: not applicable"          1 E "$F/detect.sh"
reset "$JOXER"; expect "JOXER, nothing fixed: needed"                0 E "$F/detect.sh"
out=$(E "$F/detect.sh"); check "names all three problems" [ "$(grep -c . <<<"$out")" = 3 ]
reset "$JOXER"; echo " KEYBOARD_KEY_5d=coffee" > "$T/upstream"
echo "['XF86FullScreen']" > "$T/gs/org.gnome.desktop.wm.keybindings.toggle-fullscreen"
echo "['<Super>s', 'XF86LaunchA']" > "$T/gs/org.gnome.shell.keybindings.toggle-overview"
               expect "all three already handled elsewhere: not needed" 1 E "$F/detect.sh"
reset "EA E7 93 94 95";  echo " KEYBOARD_KEY_5d=coffee" > "$T/upstream"
               expect "no fullscreen/overview keys in this row: not needed" 1 E "$F/detect.sh"
reset "$JOXER"; touch "$T/nognome"
out=$(E "$F/detect.sh"); check "not GNOME: only the lock key is reported" [ "$(grep -c . <<<"$out")" = 1 ]

echo "=== apply ==="
reset "$JOXER"; out=$(E "$F/apply.sh" 2>&1); check "apply" [ $? = 0 ]
# libinput in a session that was already running drops the new key code,
# so the last line (the one the GUI leaves up) must say to log out and in.
check "apply ends by saying to log out and back in" grep -q "^Log out and back in" <<<"$(tail -1 <<<"$out")"
check "hwdb maps the lock key to coffee"   grep -q '^ KEYBOARD_KEY_5d=coffee$' "$T/hwdb/61-nightfall-chromebook-lock-key.hwdb"
check "hwdb matches Google machines only"  grep -q '^evdev:atkbd:dmi:.*svnGoogle' "$T/hwdb/61-nightfall-chromebook-lock-key.hwdb"
check "fullscreen bound"                   grep -q "'XF86FullScreen'" "$T/gs/org.gnome.desktop.wm.keybindings.toggle-fullscreen"
check "overview bound, Super+S kept"       [ "$(gs org.gnome.shell.keybindings toggle-overview)" = "['<Super>s', 'XF86LaunchA']" ]
                expect "after apply: not needed"                     1 E "$F/detect.sh"
                expect "verify after apply: 0"                       0 E "$F/verify.sh"
check "  session started after the remap: says it works" grep -q "lock key locks the screen" <<<"$(E "$F/verify.sh")"
SS=0;           expect "  session older than the remap: still 0 (applied)" 0 E "$F/verify.sh"
check "  ... and says to log out and back in" grep -q "after you log out and back in" <<<"$(E "$F/verify.sh")"
unset SS
                E "$F/apply.sh" >/dev/null 2>&1
out=$(E "$F/apply.sh" 2>&1)
check "a second apply, remap already there: no log-out notice" not_grep "Log out" <<<"$out"
check "a second apply adds nothing twice"  [ "$(gs org.gnome.shell.keybindings toggle-overview)" = "['<Super>s', 'XF86LaunchA']" ]

check "rebuilt with systemd-hwdb update"   grep -qx "systemd-hwdb update" "$T/calls"
check "never the deprecated udevadm hwdb"  not_grep "udevadm hwdb" "$T/calls"
reset "$JOXER"; SDHWDB=/nonexistent/systemd-hwdb
                expect "no systemd-hwdb: apply still works"          0 E "$F/apply.sh"
check "  falls back to udevadm hwdb --update" grep -qx "udevadm hwdb --update" "$T/calls"
                expect "  and detect queries through udevadm"        1 E "$F/detect.sh"
                E "$F/revert.sh" >/dev/null 2>&1
check "  revert falls back too"            [ "$(grep -c "^udevadm hwdb --update$" "$T/calls")" = 2 ]
unset SDHWDB
reset "$JOXER"; E "$F/apply.sh" >/dev/null 2>&1

echo "=== revert ==="
                expect "revert"                                      0 E "$F/revert.sh"
check "hwdb file removed"                  [ ! -e "$T/hwdb/61-nightfall-chromebook-lock-key.hwdb" ]
check "overview back to Super+S only"      [ "$(gs org.gnome.shell.keybindings toggle-overview)" = "['<Super>s']" ]
reset "$JOXER"; echo "['XF86FullScreen']" > "$T/gs/org.gnome.desktop.wm.keybindings.toggle-fullscreen"
E "$F/apply.sh" >/dev/null 2>&1; E "$F/revert.sh" >/dev/null 2>&1
check "revert keeps a binding the user had before" grep -q "'XF86FullScreen'" "$T/gs/org.gnome.desktop.wm.keybindings.toggle-fullscreen"
reset "$JOXER"; echo "someone else's" > "$T/hwdb/61-nightfall-chromebook-lock-key.hwdb"; E "$F/revert.sh" >/dev/null 2>&1
check "revert leaves an hwdb file it did not write" [ -e "$T/hwdb/61-nightfall-chromebook-lock-key.hwdb" ]

echo "=== verify ==="
reset "$JOXER"; expect "nothing done: 1"                             1 E "$F/verify.sh"
reset "$JOXER"; echo " KEYBOARD_KEY_5d=coffee" > "$T/upstream"
echo "['XF86FullScreen']" > "$T/gs/org.gnome.desktop.wm.keybindings.toggle-fullscreen"
echo "['XF86LaunchA']" > "$T/gs/org.gnome.shell.keybindings.toggle-overview"
                expect "all handled by something else: 3"            3 E "$F/verify.sh"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
