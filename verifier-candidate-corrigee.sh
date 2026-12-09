#!/usr/bin/env bash
# Vérifie et démarre uniquement la candidate remasterisée de test.
set -euo pipefail
d=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
build="$root/candidate-cache-zstd"
iso=lesbin-0.15-x86_64.iso
vm=corrigee-uefi
port=22024
evidence="$root/preuves/vm-$vm"
mkdir -p "$evidence"
for _ in {1..100}; do
    if [[ -s "$build/iso.json" ]]; then
        break
    fi
    sleep 3
done
test -s "$build/iso.json"
(cd "$build" && sha256sum -c "$iso.sha256") | tee "$build/preuves/verification-iso.log"
LESBIN_VM_AVX=off LESBIN_VM_RAM=6144 LESBIN_VM_CPUS=4 setsid -f "$d/vm.sh" "$build/$iso" "$vm" uefi "$port"
for _ in {1..120}; do
    if "$d/ssh-vm.sh" "$port" anon '(. /etc/os-release; test "$VERSION_ID" = 0.15)' >/dev/null 2>&1; then
        break
    fi
    sleep 3
done
"$d/ssh-vm.sh" "$port" anon '
    set -eu
    test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
    grep -q "root=live:" /proc/cmdline
    test -d /sys/firmware/efi
    grep -E "^(VERSION_ID|ID)=" /etc/os-release
    test "$(xbps-query -p state zstd)" = installed
    xbps-query -p pkgver zstd
    zstd --version
    grep -Fx "export XDG_CACHE_HOME=/root/.cache" /usr/local/libexec/lesbin-install
    test "$(stat -c %u "$HOME")" = "$(id -u)"
    echo "PASS démarrage UEFI de la candidate corrigée et dépendance Zstandard"
' | tee "$evidence/candidate-corrigee.log"
