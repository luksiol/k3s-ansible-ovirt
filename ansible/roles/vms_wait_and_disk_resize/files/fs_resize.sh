#!/bin/bash
set -euo pipefail

touch /var/log/fs-resize-service-invoked
exec > >(tee >(logger -t fs-resize-service)) 2>&1

MNT="${1:-/}"
SRC=$(findmnt -n --evaluate -o SOURCE --target "$MNT" | sed 's/\[.*\]$//')
FSTYPE=$(findmnt -n -o FSTYPE --target "$MNT")
fs_size() { df -B1 --output=size "$MNT" | tail -n1 | tr -d ' '; }
BEFORE=$(fs_size)

grow_dev() {
  local dev name disk num mystart p
  dev=$(readlink -f "$1")
  name=$(basename "$dev")

  if [ -f "/sys/class/block/$name/partition" ]; then
    num=$(cat "/sys/class/block/$name/partition")
    disk=$(lsblk -ndo PKNAME "$dev" | head -n1)

    mystart=$(cat "/sys/class/block/$name/start")
    for p in /sys/class/block/"$disk"/"$disk"*/; do
      if [ "$(cat "$p/start")" -gt "$mystart" ]; then
        echo "ERROR: $dev is not the last partition on /dev/$disk (found $(basename "$p") after it) - cannot extend" >&2
        exit 1
      fi
    done
  else
    disk=$name
    num=""
  fi

  local rescan="/sys/class/block/$disk/device/rescan"
  [ -w "$rescan" ] && echo 1 > "$rescan" || true

  if [ -n "$num" ]; then
    # rc=1 => NOCHANGE, to nie błąd
    growpart "/dev/$disk" "$num" || [ $? -eq 1 ]
  fi
  udevadm settle
}

case "$(lsblk -ndo TYPE "$SRC" | head -n1)" in
  lvm)
    VG=$(lvs --noheadings -o vg_name "$SRC" | xargs)
    LV=$(lvs --noheadings -o lv_path "$SRC" | xargs)
    PVS=$(pvs --noheadings -o pv_name -S "vg_name=$VG" | xargs)
    for pv in $PVS; do
      grow_dev "$pv"
      pvresize "$pv"
    done
    if [ "$(vgs --noheadings -o vg_free_count "$VG" | xargs)" -gt 0 ]; then
      lvextend -r -l +100%FREE "$LV"
    fi
    ;;
  part|disk)
    grow_dev "$SRC"
    case "$FSTYPE" in
      ext2|ext3|ext4) resize2fs "$SRC" ;;
      xfs)            xfs_growfs "$MNT" ;;
      btrfs)          btrfs filesystem resize max "$MNT" ;;
      *) echo "Unsupported FS: $FSTYPE" >&2; exit 1 ;;
    esac
    ;;
  *)
    echo "Unsupported device type for $SRC" >&2
    exit 1
    ;;
esac

AFTER=$(fs_size)
if [ "$AFTER" -gt "$BEFORE" ]; then
  echo "GROWN $MNT: $BEFORE -> $AFTER"
else
  echo "UNCHANGED $MNT: $BEFORE"
fi

