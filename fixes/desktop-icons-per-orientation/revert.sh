#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

for d in "$DING_USER" "$DING_SYS"; do
    app="$d/app"
    [ -e "$app/nightfallPlaces.js" ] || patched "$d" || continue
    run=""
    [ -w "$app" ] || run="$SUDO"
    # The backup is restored only over our own file: after a package update
    # fileItem.js is the new version's, and the backup is the old one.
    $run bash -s -- "$app" <<'ROOT'
set -euo pipefail
app="$1"; orig="$app/fileItem.js.chromebook-fixer.orig"
if grep -qsF 'imports.nightfallPlaces' "$app/fileItem.js"; then
    [ -f "$orig" ] || { echo "no backup at $orig; reinstall Desktop Icons NG" >&2; exit 1; }
    mv "$orig" "$app/fileItem.js"
fi
rm -f "$orig" "$app/nightfallPlaces.js"
ROOT
    echo "removed from $d; log out and back in"
done
