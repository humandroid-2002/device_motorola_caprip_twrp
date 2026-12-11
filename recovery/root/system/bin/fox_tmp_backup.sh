#!/system/bin/sh

LOG=/tmp/fox_tmp_backup.log
exec >>"$LOG" 2>&1
echo "=== fox_tmp_backup start: $(date) ==="

sleep 60

MNT=""
MOUNTED_BY_US=0

for mp in /external_sd /sdcard1 /storage/sdcard1; do
    if grep -q " $mp " /proc/mounts 2>/dev/null; then
        MNT="$mp"
        echo "External SD already mounted at $MNT"
        break
    fi
done

if [ -z "$MNT" ]; then
    for dev in /dev/block/mmcblk1p1 /dev/block/mmcblk1 /dev/block/mmcblk1p2; do
        [ -b "$dev" ] || continue
        mp=$(grep -m1 "^$dev " /proc/mounts 2>/dev/null | cut -d' ' -f2)
        if [ -n "$mp" ]; then
            MNT="$mp"
            echo "External SD device $dev mounted at $MNT"
            break
        fi
    done
fi

if [ -z "$MNT" ]; then
    mkdir -p /external_sd
    for dev in /dev/block/mmcblk1p1 /dev/block/mmcblk1 /dev/block/mmcblk1p2; do
        [ -b "$dev" ] || continue
        echo "Trying external SD device $dev"
        if mount -t auto -o rw "$dev" /external_sd 2>/dev/null; then
            MNT=/external_sd
            MOUNTED_BY_US=1
            echo "Mounted $dev on $MNT"
            break
        fi
        for fs in vfat exfat ext4 f2fs ntfs; do
            if mount -t "$fs" -o rw "$dev" /external_sd 2>/dev/null; then
                MNT=/external_sd
                MOUNTED_BY_US=1
                echo "Mounted $dev ($fs) on $MNT"
                break 2
            fi
        done
    done
fi

if [ -z "$MNT" ]; then
    echo "External SD not found or not mountable"
    echo "=== fox_tmp_backup end: $(date) ==="
    exit 1
fi

DEST="$MNT/fox_tmp_backup_$(date +%Y%m%d_%H%M%S)"
if ! mkdir -p "$DEST"; then
    echo "Unable to create $DEST"
    [ "$MOUNTED_BY_US" = "1" ] && umount "$MNT" 2>/dev/null
    echo "=== fox_tmp_backup end: $(date) ==="
    exit 1
fi

echo "Saving /tmp to $DEST"
date > "$DEST/backup_info.txt"
getprop >> "$DEST/backup_info.txt"
ls -la /tmp >> "$DEST/backup_info.txt"

if command -v logcat >/dev/null 2>&1; then
    timeout 5 logcat -d -b all > /tmp/fox_logcat.txt 2>/dev/null || true
fi
dmesg > /tmp/fox_tmp_backup.dmesg 2>/dev/null || true

if command -v tar >/dev/null 2>&1; then
    if ! tar -cf - -C /tmp . 2>>"$LOG" | tar -xf - -C "$DEST" --no-same-owner --no-same-permissions 2>>"$LOG"; then
        echo "tar copy failed; falling back to cp"
        cp -a /tmp/. "$DEST/" 2>>"$LOG" || cp -R /tmp/. "$DEST/" 2>>"$LOG"
    fi
else
    cp -a /tmp/. "$DEST/" 2>>"$LOG" || cp -R /tmp/. "$DEST/" 2>>"$LOG"
fi

sync
echo "Saved files:"
ls -la "$DEST"

if [ "$MOUNTED_BY_US" = "1" ]; then
    sync
    umount "$MNT" 2>/dev/null
    echo "Unmounted $MNT"
fi

echo "=== fox_tmp_backup end: $(date) ==="
