#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# exit 0 = needed, 1 = not needed / not applicable, 2 = cannot tell,
#      4 = available (an improvement, not a fault)
set -uo pipefail

MODINFO="${MODINFO:-modinfo}"
SYSTEMD_SYSTEM_DIR="${SYSTEMD_SYSTEM_DIR:-/etc/systemd/system}"
SWAPS="${PROC_SWAPS:-/proc/swaps}"
"$MODINFO" zram >/dev/null 2>&1 || exit 1          # kernel cannot do it
[ -e "${ZRAM_GENERATOR_CONF:-/etc/systemd/zram-generator.conf}" ] && exit 1   # already ours

# A hand-rolled zram unit is worth replacing even when it happens to be working.
# These race the zram module: they write to /sys/block/zram0/disksize, which does
# not exist until the module loads, and nothing orders them after it. Observed on
# the reference machine failing on one boot and succeeding on the next.
for unit in zram-init zram-swap zramswap; do
    if [ -e "$SYSTEMD_SYSTEM_DIR/$unit.service" ]; then
        state=$(systemctl is-active "$unit.service" 2>/dev/null || true)
        echo "$unit.service configures zram by hand (currently $state) and races the"
        echo "zram module at boot; systemd-zram-generator does this without the race"
        exit 0
    fi
done

grep -q '^/dev/zram' "$SWAPS" 2>/dev/null && exit 1

# Where does swap go today? Only eMMC makes this a fault (slow small writes,
# limited, unreplaceable flash). On NVMe or UFS it is still an improvement
# - pages stay in RAM, compressed - but nothing is wrong without it. The
# x360 (UFS) used to be told its swap "would go to eMMC".
disk_kind() {   # disk_kind <block device path>  ->  eMMC | NVMe | disk
    local dev parent
    dev=$(readlink -f "$1" 2>/dev/null); dev=${dev##*/}
    parent=$(basename "$(readlink -f "/sys/class/block/$dev/.." 2>/dev/null)" 2>/dev/null)
    [ -e "/sys/class/block/$dev/partition" ] || parent=$dev
    case "$parent" in
        mmcblk*) echo eMMC ;;
        nvme*)   echo NVMe ;;
        *)       echo disk ;;
    esac
}
where=""
while read -r name type _; do
    [ "$name" = Filename ] && continue
    case "$type" in
        file) src=$(findmnt -no SOURCE -T "$name" 2>/dev/null | sed 's/\[.*//') ;;
        *)    src=$name ;;
    esac
    [ -n "$src" ] && where="$where $(disk_kind "$src")"
done < "$SWAPS"
if [ -z "$where" ]; then
    echo "no swap at all; zram would give memory-hungry apps room before they are killed"
    exit 4
fi
case "$where" in
    *eMMC*) echo "no zram swap configured; swap goes to eMMC, which is slow and wears out"
            exit 0 ;;
esac
echo "no zram swap configured; swap goes to the$(echo "$where" | tr ' ' '\n' | sort -u | tr '\n' ' ' | sed 's/ $//') drive. zram would keep it in RAM, compressed"
exit 4
