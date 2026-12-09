#!/usr/bin/env bash
# Crée un vrai point de restauration sur la racine ext4 de la VM dédiée.
set -euo pipefail
test "$(cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
test "$(hostname)" = lesbin-uefi-test
test "$(findmnt -rn -o SOURCE /)" = /dev/vda2
test "$(findmnt -rn -o FSTYPE /)" = ext4
test "$(findmnt -rn -o FSTYPE /boot)" = vfat
grep -Fx 'VERSION_ID="0.15"' /etc/os-release
cfg=/efi/lesbin/limine.conf
system_fixture=/etc/lesbin-savepoint-test.conf
home_fixture=/home/lesbintest/lesbin-savepoint-test.txt
printf 'avant système\n' > "$system_fixture"
runuser -u lesbintest -- sh -c 'printf "%s\n" "avant utilisateur" > "$1"' sh "$home_fixture"
sha256sum "$cfg"
time /usr/libexec/lesbin/savepoints create 'Essai ext4 installé en UEFI'
printf 'après système\n' > "$system_fixture"
runuser -u lesbintest -- sh -c 'printf "%s\n" "après utilisateur" > "$1"' sh "$home_fixture"
/usr/libexec/lesbin/limine save '{"timeout":8}'
grep -Fx 'timeout: 8' "$cfg"
echo 'PASS préparation de la restauration du système installé'
