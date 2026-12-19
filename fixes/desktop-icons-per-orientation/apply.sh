#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

d=$(ding_dir) || { echo "Desktop Icons NG is not installed" >&2; exit 1; }
current "$d" && { echo "already in place in $d"; exit 0; }

new=""
if ! patched "$d"; then
    new=$(mktemp); trap 'rm -f "$new"' EXIT
    python3 -I "$FIX_DIR/patch.py" "$d/app/fileItem.js" "$new"
fi
run=""
[ -w "$d/app" ] || run="$SUDO"
$run bash -s -- "$d/app" "$MODULE" "$new" <<'ROOT'
set -euo pipefail
app="$1"; module="$2"; new="$3"
# The module first: a patched fileItem.js without it would not load.
install -m 0644 "$module" "$app/nightfallPlaces.js"
if [ -n "$new" ]; then
    cp -p "$app/fileItem.js" "$app/fileItem.js.chromebook-fixer.orig"
    install -m 0644 "$new" "$app/fileItem.js"
fi
ROOT
echo "installed in $d"
echo "Log out and back in to load it."
