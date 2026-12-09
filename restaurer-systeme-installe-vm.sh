#!/usr/bin/env bash
# Restaure le clone du disque installé, depuis le live UEFI de secours.
set -euo pipefail
test "$(cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
grep -q 'root=live:' /proc/cmdline
test -d /sys/firmware/efi
test "$(blockdev --getsize64 /dev/vda)" = 48318382080
test "$(lsblk -dnro NAME,TYPE | awk '$2 == "disk" && $1 != "sda" {print $1}')" = vda
target=$(mktemp -d /tmp/lesbin-recuperation.XXXXXX)
clean() {
    for path in "$target/boot" "$target/efi" "$target"; do
        if mountpoint -q "$path"; then
            umount "$path"
        fi
    done
    rmdir "$target"
}
trap clean EXIT
mount -t ext4 /dev/vda2 "$target"
grep -Fx lesbin-uefi-test "$target/etc/hostname"
mount -t vfat -o umask=0077 /dev/vda1 "$target/efi"
mount --bind "$target/efi/lesbin" "$target/boot"
cfg="$target/efi/lesbin/limine.conf"
file="$target/etc/lesbin-savepoint-test.conf"
home="$target/home/lesbintest/lesbin-savepoint-test.txt"
grep -Fx 'après système' "$file"
grep -Fx 'après utilisateur' "$home"
grep -Fx 'timeout: 8' "$cfg"
identifier=$(python3 - "$target" <<'PY'
import json
import sys
from pathlib import Path
points = json.loads((Path(sys.argv[1])/'var/lib/lesbin-control/savepoints.json').read_text())
print(next(point['id'] for point in points if point['label'] == 'Essai ext4 installé en UEFI'))
PY
)
time /usr/libexec/lesbin/restore-offline "$target" "$identifier"
grep -Fx 'avant système' "$file"
grep -Fx 'après utilisateur' "$home"
grep -Fx 'timeout: 5' "$cfg"
sync
echo 'PASS restauration hors ligne du système installé, FAT et home contrôlés'
