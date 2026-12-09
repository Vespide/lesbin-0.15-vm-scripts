#!/usr/bin/env bash
# Interaction Calamares pour la VM de validation UEFI, avec garde disque et firmware.
set -euo pipefail
d=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
proof="$root/preuves/vm-reprise-uefi"
remote=("$d/ssh-vm.sh" 22025 anon)
environment='export DISPLAY=:3 XAUTHORITY=/tmp/lesbin-xvfb-3.auth;'
guard='test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test &&
    grep -q "root=live:" /proc/cmdline &&
    test -d /sys/firmware/efi &&
    test "$(sudo blockdev --getsize64 /dev/vda)" = 48318382080 &&
    test "$(lsblk -dnro NAME,TYPE | awk '\''$2 == "disk" && $1 != "sda" {print $1}'\'')" = vda || exit 1;'
window='w=$(xdotool search --onlyvisible --name "^LesBin 0.15 Installer$" | head -1); test -n "$w";'
case "${1-}" in
    start)
        for _ in {1..120}; do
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
            nohup sudo -EH env LANG=en_US.UTF-8 QT_QUICK_BACKEND=software QT_XCB_GL_INTEGRATION=none /usr/local/libexec/lesbin-install -d > /tmp/lesbin-calamares-reprise.log 2>&1 < /dev/null &
            '
        ;;
    next)
        "${remote[@]}" "$guard $environment $window"' xdotool windowfocus "$w"; xdotool mousemove --window "$w" 880 582 click 1'
        ;;
    click)
        [[ ${2-} =~ ^[0-9]{1,4}$ && ${3-} =~ ^[0-9]{1,4}$ ]]
        "${remote[@]}" "$guard $environment $window xdotool mousemove ${2} ${3} click 1"
        ;;
    users)
        "${remote[@]}" "$guard $environment $window"' read -r pw
            xdotool mousemove --window "$w" 286 46 click 1 type --clearmodifiers "LesBin VM Test"
            xdotool mousemove --window "$w" 283 102 click 1 key ctrl+a type --clearmodifiers "lesbintest"
            xdotool mousemove --window "$w" 285 159 click 1 key ctrl+a type --clearmodifiers "lesbin-uefi-test"
            xdotool mousemove --window "$w" 286 216 click 1 type --clearmodifiers "$pw"
            xdotool mousemove --window "$w" 476 216 click 1 type --clearmodifiers "$pw"
            ' < "$root/build/reprise-uefi-credential"
        ;;
    capture)
        [[ ${2-} =~ ^[a-zA-Z0-9-]+$ ]]
        "${remote[@]}" "$environment import -window root png:-" > "$proof/$2.png"
        ;;
    log)
        "${remote[@]}" 'sudo tail -100 /tmp/lesbin-calamares-reprise.log' |
            sed -E 's/(password[^:]*: ).*/\1[masqué]/I'
        ;;
    *) exit 2 ;;
esac
