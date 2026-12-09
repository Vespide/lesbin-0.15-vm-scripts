#!/usr/bin/env bash
# Ce test tourne exclusivement sur une VM live identifiée par son DMI de test.
set -euo pipefail
test "$(cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
grep -q 'root=live:' /proc/cmdline
test "$(id -u)" = 0
test -x /usr/libexec/lesbin/savepoints
workspace=$(mktemp -d /tmp/lesbin-snap-test.XXXXXX)
target="$workspace/racine"
mkdir "$target"
cleanup() {
    for sub in efi boot '' ; do
        if mountpoint -q "$target/$sub"; then umount "$target/$sub"; fi
    done
    rm -rf -- "$workspace"
}
trap cleanup EXIT
for fs in ext4 btrfs; do
    truncate -s 2G "$workspace/$fs.img"
    if [[ $fs == btrfs ]]; then
        mkfs.btrfs -q -f "$workspace/$fs.img"
        mount -o loop "$workspace/$fs.img" "$target"
        btrfs subvolume create "$target/@"
        umount "$target"
        mount -o loop,subvol=@ "$workspace/$fs.img" "$target"
    else
        mkfs.ext4 -q -F "$workspace/$fs.img"
        mount -o loop "$workspace/$fs.img" "$target"
    fi
    mkdir "$target/boot" "$target/efi"
    for volume in boot efi; do
        truncate -s 80M "$workspace/$fs-$volume.img"
        mkfs.vfat -F 32 "$workspace/$fs-$volume.img" >/dev/null
        mount -o loop "$workspace/$fs-$volume.img" "$target/$volume"
    done
    python3 -I - "$target" "$fs" <<'PY'
from pathlib import Path
import sys
sys.path.insert(0, '/usr/libexec/lesbin')
import savepoints

root = Path(sys.argv[1])
kind = sys.argv[2]
state = root / 'var/lib/lesbin-control'
state.mkdir(parents=True)
savepoints.POINTS = state/'points'
savepoints.CATALOG = state/'savepoints.json'
fixtures = {
    'etc/os-release': 'VARIANT_ID=lesbin',
    'etc/test': 'avant',
    'home/test/data': 'privé',
    'var/db/xbps/pkgdb-0.38.plist': 'paquets',
    'boot/vmlinuz-test': 'noyau',
    'boot/initramfs-test.img': 'initramfs',
    'efi/lesbin/limine.conf': 'configuration',
    'efi/EFI/Microsoft/bootmgfw.efi': 'autre chargeur',
}
for path, value in fixtures.items():
    file = root/path
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(value)
identifier = savepoints.create(f'Vérification VM {kind}', root)
point = savepoints.point(identifier)
(root/'etc/test').write_text('après')
(root/'home/test/data').write_text('édité')
(root/'boot/vmlinuz-test').write_text('autre noyau')
(root/'boot/vmlinuz-inutile').write_text('à retirer')
(root/'efi/EFI/Microsoft/bootmgfw.efi').write_text('non concerné')
savepoints.restore(root, point)
assert (root/'etc/test').read_text() == 'avant'
assert (root/'boot/vmlinuz-test').read_text() == 'noyau'
assert not (root/'boot/vmlinuz-inutile').exists()
assert (root/'home/test/data').read_text() == 'édité'
assert (root/'efi/EFI/Microsoft/bootmgfw.efi').read_text() == 'non concerné'
savepoints.retain(1)
savepoints.remove(identifier)
print('PASS restauration de fichiers réelle', kind, flush=True)
PY
    umount "$target/efi"
    umount "$target/boot"
    umount "$target"
done
