#!/usr/bin/env bash
# Pilote Calamares pour l'essai d'installation BIOS (VM SeaBIOS, disque MBR).
# Adapté de calamares-reprise-uefi.sh : mêmes garde-fous, mais le disque doit
# être /dev/vda, le firmware doit être BIOS et la table doit rester MBR.
set -euo pipefail
d=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
proof="$root/preuves/${BIOS_PROOF:-vm-bios-install}"
remote=("$d/ssh-vm.sh" "${BIOS_VM_PORT:-22031}" anon)
environment='export DISPLAY=:3 XAUTHORITY=/tmp/lesbin-xvfb-3.auth;'
guard='test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test &&
    grep -q "root=live:" /proc/cmdline &&
    test ! -d /sys/firmware/efi &&
    test "$(sudo blockdev --getsize64 /dev/vda)" = 48318382080 &&
    test "$(lsblk -dnro NAME,TYPE | awk '\''$2 == "disk" && $1 != "sda" {print $1}'\'')" = vda || exit 1;'
window='w=$(xdotool search --onlyvisible --name "^LesBin 0.15 Installer$" | head -1); test -n "$w";'
case "${1-}" in
    start)
        for _ in {1..150}; do
            if "${remote[@]}" '(. /etc/os-release; test "$VERSION_ID" = 0.15)' >/dev/null 2>&1; then
                break
            fi
            sleep 2
        done
        "${remote[@]}" "$guard"' umask 077; cat > /tmp/lesbin-test-Xvfb; chmod 700 /tmp/lesbin-test-Xvfb' < "$root/build/outils/usr/bin/Xvfb"
        "${remote[@]}" "$guard $environment"'
            umask 077
            touch "$XAUTHORITY"
            xauth -f "$XAUTHORITY" add :3 . "$(mcookie)"
            nohup /tmp/lesbin-test-Xvfb :3 -noreset -screen 0 1280x800x24 -nolisten tcp -auth "$XAUTHORITY" > /tmp/lesbin-xvfb.log 2>&1 < /dev/null &
            for i in {1..10}; do xdpyinfo >/dev/null 2>&1 && break; sleep 1; done
            xdpyinfo >/dev/null 2>&1 || exit 1
            nohup sudo -EH env LANG=en_US.UTF-8 QT_QUICK_BACKEND=software QT_XCB_GL_INTEGRATION=none /usr/local/libexec/lesbin-install -d > /tmp/lesbin-calamares-bios.log 2>&1 < /dev/null &
            '
        ;;
    click)
        [[ ${2-} =~ ^[0-9]{1,4}$ && ${3-} =~ ^[0-9]{1,4}$ ]]
        "${remote[@]}" "$guard $environment $window xdotool mousemove --window \"\$w\" ${2} ${3} click 1"
        ;;
    key)
        [[ ${2-} =~ ^[a-zA-Z0-9+]+$ ]]
        "${remote[@]}" "$guard $environment $window xdotool windowfocus \"\$w\" key ${2}"
        ;;
    type)
        "${remote[@]}" "$guard $environment $window xdotool windowfocus \"\$w\" type --clearmodifiers \"${2-}\""
        ;;
    capture)
        [[ ${2-} =~ ^[a-zA-Z0-9-]+$ ]]
        "${remote[@]}" "$environment import -window root png:-" > "$proof/$2.png"
        ;;
    log)
        "${remote[@]}" 'sudo tail -120 /tmp/lesbin-calamares-bios.log' |
            sed -E 's/(password[^:]*: ).*/\1[masqué]/I'
        ;;
    table)
        "${remote[@]}" 'sudo sfdisk -d /dev/vda; sudo lsblk -o NAME,SIZE,FSTYPE,PARTTYPENAME /dev/vda'
        ;;
    *) exit 2 ;;
esac
