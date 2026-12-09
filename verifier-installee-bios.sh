#!/usr/bin/env bash
# Vérifie hors ligne le disque installé par l'essai BIOS (preuves/vm-bios-install).
# Lecture seule : nbd en -r, montages ro, aucun accès aux disques de l'hôte.
set -uo pipefail
root=/2tb/anasoft/LesBin/0.15
proof=$root/preuves/${BIOS_PROOF:-vm-bios-install}
img=$proof/bios.qcow2
out=$proof/verification-installee.txt
nbd=/dev/nbd0
cleanup() {
    sudo -n umount /mnt/bios-boot /mnt/bios-root 2>/dev/null
    sudo -n qemu-nbd -d "$nbd" >/dev/null 2>&1
}
trap cleanup EXIT
[[ -f $img ]] || { echo "image absente : $img" >&2; exit 1; }
sudo -n modprobe nbd max_part=8
sudo -n qemu-nbd -r -c "$nbd" "$img"
for _ in {1..15}; do [[ -b ${nbd}p2 ]] && break; sleep 1; done
sudo -n mkdir -p /mnt/bios-boot /mnt/bios-root
{
    echo "# Verification hors ligne du disque installe en BIOS"
    echo "# date: $(date -Ins)"
    echo "# image: ${img#$root/}"
    echo
    echo "## table de partition"
    sudo -n sfdisk -d "$nbd"
    echo "## systemes de fichiers"
    sudo -n blkid ${nbd}p1 ${nbd}p2
    echo
    # arrêt forcé du dernier essai : le journal ext4 n'est pas rejoué en lecture seule
    sudo -n mount -o ro,noload ${nbd}p2 /mnt/bios-root
    sudo -n mount -o ro ${nbd}p1 /mnt/bios-boot
    echo "## os-release"
    sudo -n cat /mnt/bios-root/etc/os-release
    echo
    echo "## noyau dans la FAT32 (limine)"
    sudo -n ls /mnt/bios-boot/lesbin
    echo
    echo "## limine.conf"
    sudo -n cat /mnt/bios-boot/limine/limine.conf
    echo
    echo "## fstab"
    sudo -n cat /mnt/bios-root/etc/fstab
    echo
    echo "## services runit actives"
    sudo -n ls /mnt/bios-root/etc/runit/runsvdir/default
    echo
    printf '## sshd active ? '
    if sudo -n test -e /mnt/bios-root/etc/runit/runsvdir/default/sshd; then echo OUI; else echo NON; fi
    echo
    echo "## sauvegarde MBR limine"
    sudo -n ls -l /mnt/bios-root/var/lib/limine-mbr-backup 2>&1
    echo
    printf '## modules LesBin : '
    sudo -n ls /mnt/bios-root/usr/libexec/lesbin 2>&1 | tr '\n' ' '
    echo
    printf '## actions polkit org.lesbin.control : '
    sudo -n grep -c 'org.lesbin.control' /mnt/bios-root/usr/share/polkit-1/actions/*.policy 2>/dev/null | awk -F: '{s+=$2} END {print s+0}'
    echo
    printf '## signature MBR : '
    sudo -n dd if="$nbd" bs=1 skip=3 count=7 2>/dev/null
    echo
    echo "## paquets XBPS installes"
    sudo -n chroot /mnt/bios-root xbps-query -l 2>/dev/null | wc -l
} >"$out" 2>&1
cat "$out"
