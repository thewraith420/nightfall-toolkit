#!/usr/bin/env python3
"""patch.py <fileItem.js> [out]: add per-layout icon positions.

Every anchor must appear exactly once, or nothing is written (exit 1). Without
out it only checks."""
import sys

EDITS = [
    ("const ShowErrorPopup = imports.showErrorPopup;\n",
     "const ShowErrorPopup = imports.showErrorPopup;\n"
     "const NightfallPlaces = imports.nightfallPlaces;\n"),
    ("        this._savedCoordinates = this._readCoordinatesFromAttribute(fileInfo, 'metadata::nautilus-icon-position');\n",
     "        this._savedCoordinates = this._readCoordinatesFromAttribute(fileInfo, 'metadata::nautilus-icon-position');\n"
     "        this._places = NightfallPlaces.parse(fileInfo.get_attribute_as_string('metadata::ding-icon-positions'));\n"),
    ("""    get savedCoordinates() {
        return this._savedCoordinates;
    }
""", """    get savedCoordinates() {
        return NightfallPlaces.get(this._savedCoordinates, this._places,
            NightfallPlaces.layoutKey(this._desktopManager._desktopList));
    }
"""),
    ("""            if (pos != null) {
                this._savedCoordinates = [pos[0], pos[1]];
                info.set_attribute_string('metadata::nautilus-icon-position', `${pos[0]},${pos[1]}`);
            } else {
                this._savedCoordinates = null;
                info.set_attribute_string('metadata::nautilus-icon-position', '');
            }
""", """            const saved = NightfallPlaces.put(this._savedCoordinates, this._places,
                NightfallPlaces.layoutKey(this._desktopManager._desktopList), pos);
            this._savedCoordinates = saved.single;
            this._places = saved.places;
            info.set_attribute_string('metadata::nautilus-icon-position',
                saved.single ? `${saved.single[0]},${saved.single[1]}` : '');
            info.set_attribute_string('metadata::ding-icon-positions', NightfallPlaces.format(saved.places));
"""),
]

src = open(sys.argv[1], encoding="utf-8").read()
for old, new in EDITS:
    if src.count(old) != 1:
        sys.exit(f"this DING version differs from the one the fix was made for: {old.strip().splitlines()[0]}")
    src = src.replace(old, new)
if len(sys.argv) > 2:
    open(sys.argv[2], "w", encoding="utf-8").write(src)
