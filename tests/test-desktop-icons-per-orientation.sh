#!/bin/bash
# fixes/desktop-icons-per-orientation against fixtures: the position logic
# under node, and the patch/apply/revert cycle on a fake DING whose
# fileItem.js holds the anchor lines. FIXER_SUDO=env; nothing real is touched.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
F="$REPO/fixes/desktop-icons-per-orientation"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
expect() { local name="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local got=$?
    if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name  (want $want, got $got)"; fi; }
check() { local name="$1"; shift; if "$@"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $name"; fi; }

# The anchors patch.py edits, as DING v85 and Ubuntu 26.04 both have them.
fixture() {   # fixture <dir>
    mkdir -p "$1/app"
    cat > "$1/app/fileItem.js" <<'JS'
const ShowErrorPopup = imports.showErrorPopup;

var FileItem = class {
    constructor(desktopManager, fileInfo) {
        this._desktopManager = desktopManager;
        this._savedCoordinates = this._readCoordinatesFromAttribute(fileInfo, 'metadata::nautilus-icon-position');
    }

    get savedCoordinates() {
        return this._savedCoordinates;
    }

    set savedCoordinates(pos) {
        try {
            let info = new Gio.FileInfo();
            if (pos != null) {
                this._savedCoordinates = [pos[0], pos[1]];
                info.set_attribute_string('metadata::nautilus-icon-position', `${pos[0]},${pos[1]}`);
            } else {
                this._savedCoordinates = null;
                info.set_attribute_string('metadata::nautilus-icon-position', '');
            }
            this.file.set_attributes_from_info(info, Gio.FileQueryInfoFlags.NONE, null);
        } catch (e) {
            print(e);
        }
    }
};
JS
}
S="$T/sys"; U="$T/user"; DESK="GNOME"
reset() { rm -rf "$S" "$U" "$T/iio"; mkdir -p "$T/iio/iio:device0"; : > "$T/iio/iio:device0/in_accel_x_raw"; DESK=ubuntu:GNOME; }
E() { env DING_SYS="$S" DING_USER="$U" IIO_DEVICES="$T/iio" XDG_CURRENT_DESKTOP="$DESK" UBUNTU_MODE="$T/nomode" FIXER_SUDO=env FIX_DIR="$F" "$@"; }

echo "=== positions (node) ==="
check "position logic" node - "$F/nightfallPlaces.js" "$T" <<'JS'
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const m = {};
vm.createContext(m);
vm.runInContext(fs.readFileSync(process.argv[2], 'utf8'), m);
const same = (a, b) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b);
const L = '1366x768', P = '768x1366';
same(m.layoutKey([{x: 0, y: 0, width: 1366, height: 768}]), L);
same(m.layoutKey([{x: 0, y: 0, width: 1920, height: 1080}, {x: 1920, y: 0, width: 1366, height: 768}]), '3286x1080');
same(m.parse(m.format({[L]: [1, 2], [P]: [3, 4]})), {[L]: [1, 2], [P]: [3, 4]});
same(m.parse('junk;1x1:a,b;'), {});
// A position from before this change: shown in either layout.
same(m.get([700, 100], {}, P), [700, 100]);
// First move in portrait keeps the landscape spot.
let s = m.put([1200, 100], {}, P, [50, 900]);
same(m.get(s.single, s.places, P), [50, 900]);
same(m.get(s.single, s.places, L), [1200, 100]);
// And each layout then moves on its own; the second write of a drag too.
s = m.put(s.single, s.places, L, [600, 300]);
s = m.put(s.single, s.places, L, [610, 310]);
same(m.get(s.single, s.places, P), [50, 900]);
same(m.get(s.single, s.places, L), [610, 310]);
same(s.single, [610, 310]);
// A position that does not fit the rotated screen is not filed under it.
assert.strictEqual(m.put([1200, 100], {}, L, [1, 1]).places[P], undefined);
// DING emptied the single position (drop, move): stale entries are ignored and dropped.
same(m.get(null, {[L]: [5, 5]}, L), null);
same(m.put(null, {[L]: [5, 5]}, P, [9, 9]).places, {[P]: [9, 9]});
same(m.put([1, 1], {[L]: [5, 5]}, P, null), {single: null, places: {}});
JS

echo "=== which copy, detect ==="
reset;                      expect "no DING: not applicable"              1 E "$F/detect.sh"
reset; fixture "$S";        expect "system DING: available"               4 E "$F/detect.sh"
rm -rf "$T/iio";            expect "cannot rotate: not applicable"        1 E "$F/detect.sh"
reset; fixture "$S"; echo "// other version" > "$S/app/fileItem.js"
                            expect "unknown DING version: cannot tell"    2 E "$F/detect.sh"
                            expect "  and apply refuses"                  1 E "$F/apply.sh"
check "  leaving it untouched" [ "$(cat "$S/app/fileItem.js")" = "// other version" ]

echo "=== apply, revert ==="
reset; fixture "$S"; fixture "$U"; cp "$S/app/fileItem.js" "$T/pristine"
                            expect "Ubuntu session, both copies: apply"   0 E "$F/apply.sh"
check "  patches the system copy"   grep -q imports.nightfallPlaces "$S/app/fileItem.js"
check "  and not the ignored one"   cmp -s "$T/pristine" "$U/app/fileItem.js"
check "  with the module"           cmp -s "$F/nightfallPlaces.js" "$S/app/nightfallPlaces.js"
check "  result is valid JavaScript" node --check "$S/app/fileItem.js"
                            expect "  detect: done"                       1 E "$F/detect.sh"
                            expect "  verify: 0"                          0 E "$F/verify.sh"
                            expect "  a second apply is harmless"         0 E "$F/apply.sh"
check "  backup is still the original" cmp -s "$T/pristine" "$S/app/fileItem.js.chromebook-fixer.orig"
echo "// old" > "$S/app/nightfallPlaces.js"
                            expect "out-of-date module: needed"           0 E "$F/detect.sh"
                            E "$F/apply.sh" >/dev/null 2>&1
check "  updated, backup kept" cmp -s "$T/pristine" "$S/app/fileItem.js.chromebook-fixer.orig"
                            expect "revert"                               0 E "$F/revert.sh"
check "  original restored"  cmp -s "$T/pristine" "$S/app/fileItem.js"
check "  nothing left over"  [ "$(ls "$S/app")" = fileItem.js ]

reset; fixture "$S"; fixture "$U"; DESK=GNOME; E "$F/apply.sh" >/dev/null 2>&1
check "other sessions: the home copy is the one GNOME loads" grep -q imports.nightfallPlaces "$U/app/fileItem.js"
check "  system copy untouched" cmp -s "$T/pristine" "$S/app/fileItem.js"

reset; fixture "$S"; E "$F/apply.sh" >/dev/null 2>&1
fixture "$S"; echo "// newer" >> "$S/app/fileItem.js"; cp "$S/app/fileItem.js" "$T/newer"   # a package update
                            expect "after a package update: available again" 4 E "$F/detect.sh"
                            expect "  verify: 1"                          1 E "$F/verify.sh"
                            E "$F/revert.sh" >/dev/null 2>&1
check "  revert does not put the old file back" cmp -s "$T/newer" "$S/app/fileItem.js"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
