#!/usr/bin/env bash
# Attend les transactions et restaure le système dans un clone qcow2.
set -euo pipefail
d=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
installed="$root/preuves/vm-reprise-uefi"
rescue="$root/preuves/vm-reprise-secours"
build="$root/candidate-minihud"
iso="$build/lesbin-0.15-x86_64.iso"
credential="$root/build/reprise-uefi-credential"
tool="$root/build/outils/usr"
export SSHPASS=$(<"$credential")
guest=("$d/ssh-vm.sh" 22026 lesbintest)
live=("$d/ssh-vm.sh" 22027 anon)
mkdir -p "$rescue"
test ! -e "$rescue/test.qcow2"
for _ in {1..160}; do
    [[ -s "$build/iso.json" ]] && break
    sleep 3
done
test -s "$build/iso.json"
(cd "$build" && sha256sum -c lesbin-0.15-x86_64.iso.sha256) | tee "$build/preuves/verification-iso.log"

ready=0
for _ in {1..120}; do
    if grep -Fq 'PASS préparation de la restauration du système installé' "$installed/savepoint-système-préparation.log"; then
        state=$("${guest[@]}" 'if pgrep -f "^bash /tmp/[t]est-deb-apt-installee-vm.sh" >/dev/null; then echo occupé; else echo prêt; fi' || true)
        if [[ $state == prêt ]]; then
            ready=1
            break
        fi
    fi
    sleep 15
done
test "$ready" -eq 1
if grep -Fq 'PASS .deb Ubuntu APT' "$installed/deb.log"; then
    echo 'APT a réussi.'
else
    echo 'Le processus APT a quitté. Voir deb.log pour son résultat.'
fi
"${guest[@]}" 'sudo -S -p "" sh -euc '"'"'
    test "$(cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
    test "$(hostname)" = lesbin-uefi-test
    test "$(findmnt -rn -o SOURCE /)" = /dev/vda2
    sync
    poweroff
'"'"'' < "$credential" || true
for _ in {1..80}; do
    [[ -S "$installed/qmp" ]] || break
    sleep 1
done
test ! -S "$installed/qmp"

LD_LIBRARY_PATH="$tool/lib" "$tool/bin/qemu-img" create -f qcow2 -F qcow2 -b "$installed/test.qcow2" "$rescue/test.qcow2"
env -u SSHPASS LESBIN_VM_AVX=off LESBIN_VM_RAM=6144 LESBIN_VM_CPUS=6 \
    setsid -f "$d/vm.sh" "$iso" reprise-secours uefi 22027 install
ready=0
for _ in {1..120}; do
    if "${live[@]}" 'test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test && grep -q "root=live:" /proc/cmdline' >/dev/null 2>&1; then
        ready=1
        break
    fi
    sleep 2
done
test "$ready" -eq 1
"${live[@]}" '
    set -eu
    grep -Fx VERSION_ID=\"0.15\" /etc/os-release
    test -d /sys/firmware/efi
    test -x /usr/libexec/lesbin/publish-boot-info
    xbps-query -p pkgver zstd
    test -x /etc/skel/Desktop/minihud-0.5-x86_64.AppImage
    grep -F MINIHUD_APPIMAGE /usr/share/lesbin/control/view.py | head -1
    echo "PASS démarrage live UEFI de candidate-minihud"
' > "$rescue/candidate-live.log"
"${live[@]}" 'umask 077; cat > /tmp/lesbin-restaurer-systeme.sh' < "$d/restaurer-systeme-installe-vm.sh"
"${live[@]}" 'sudo bash /tmp/lesbin-restaurer-systeme.sh' | tee "$rescue/restauration-système.log"
grep -Fq 'PASS restauration hors ligne du système installé' "$rescue/restauration-système.log"
"${live[@]}" 'test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test && sudo poweroff' || true
for _ in {1..80}; do
    [[ -S "$rescue/qmp" ]] || break
    sleep 1
done
test ! -S "$rescue/qmp"
mv "$rescue/vars.fd" "$rescue/vars-secours.fd"
cp "$installed/vars-apres-installation.fd" "$rescue/vars.fd"
env -u SSHPASS LESBIN_VM_AVX=off LESBIN_VM_RAM=6144 LESBIN_VM_CPUS=6 LESBIN_VM_VIDEO=virtio \
    setsid -f "$d/vm.sh" "$iso" reprise-secours uefi 22028 installed
