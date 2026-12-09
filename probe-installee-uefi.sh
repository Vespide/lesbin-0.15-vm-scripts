#!/usr/bin/env bash
# Contrôles de lecture après démarrage d’un disque de test sans ISO.
set -euo pipefail
test "$(cat /proc/1/comm)" = runit
test -d /sys/firmware/efi
test "$(findmnt -rn -o SOURCE /)" = /dev/vda2
test "$(findmnt -rn -o FSTYPE /)" = ext4
if grep -q 'root=live:' /proc/cmdline || findmnt -rn /run/initramfs/live >/dev/null; then
    echo 'La session est encore live.' >&2
    exit 1
fi
grep -Fx ID=void /etc/os-release
grep -Fx 'VERSION_ID="0.15"' /etc/os-release
cat /proc/cmdline
for path in / /efi /boot; do findmnt -rn -o SOURCE,TARGET,FSTYPE "$path"; done
test -s /efi/lesbin/limine.efi
test -s /efi/lesbin/limine.conf
ls -l /boot/vmlinuz-* /boot/initramfs-*.img /efi/lesbin/limine.efi
echo 'PASS redémarrage installé UEFI ext4 par Limine'
ip -brief addr
ip route | grep '^default'
echo 'PASS route réseau du système installé'
for module in savepoints kernel limine driver gaming; do
    test -f "/usr/share/cinnamon/cinnamon-settings/modules/cs_lesbin_$module.py"
    python3 -I /usr/libexec/lesbin/dispatch.py user "$module"
done
test "$(pkaction | grep -c '^org.lesbin.control.')" = 5
echo 'PASS lecture des cinq modules et actions Polkit installées'
for package in zstd steam vulkan-loader vulkan-loader-32bit; do xbps-query -p pkgver "$package"; done
test "$(xdg-mime query default application/vnd.debian.binary-package)" = deb-install.desktop
