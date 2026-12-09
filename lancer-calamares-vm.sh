#!/usr/bin/env bash
set -euo pipefail
d=$(dirname -- "$(realpath -e -- "$0")")
name=${1:-candidate}
port=${2:-22016}
root=/2tb/anasoft/LesBin/0.15/preuves/vm-$name
ssh=("$d/ssh-vm.sh" "$port" anon)
for i in {1..100}; do
    if "${ssh[@]}" 'test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test && DISPLAY=:0 xdpyinfo | grep -q "dimensions:"'; then
        break
    fi
    sleep 2
done
"${ssh[@]}" 'test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test &&
    grep -q "root=live:" /proc/cmdline &&
    test "$(sudo blockdev --getsize64 /dev/vda)" = 48318382080 &&
    lsblk -dnro NAME,SIZE,TYPE /dev/vda &&
    DISPLAY=:0 XAUTHORITY="$HOME/.Xauthority" LANG=en_US.UTF-8 nohup sudo -EH env GTK_THEME=Adwaita XDG_CACHE_HOME=/root/.cache /usr/local/libexec/lesbin-install -d > /tmp/lesbin-calamares.log 2>&1 < /dev/null &' > "$root/calamares-lancement.log" 2>&1
