#!/bin/bash
set -euo pipefail
SUDO="${FIXER_SUDO:-sudo}"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "installing a sleep hook that stops touchpads and touchscreens waking the"
echo "machine while the lid is closed. With the lid open nothing changes."
$SUDO bash -s -- "$HOOK_SRC" "$HOOK" <<'ROOT'
set -euo pipefail
install -D -m 0755 "$1" "$2"
ROOT
echo "installed $HOOK"
