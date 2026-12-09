#!/usr/bin/env bash
# Exécute les mesures et la bascule uniquement dans la VM live de référence.
set -euo pipefail
d=$(dirname -- "$(realpath -e -- "$0")")
b=/2tb/anasoft/LesBin/0.15
p="$b/preuves/vm-base"
ssh=("$d/ssh-vm.sh" 22015 anon)
run() {
    local label=$1
    "${ssh[@]}" 'sudo sv restart lightdm' >> "$p/reconnexion.log"
    "${ssh[@]}" "python3 -B - $label" <"$d/mesurer-session.py" >"$p/$label.tsv"
}
session='pid=$(pgrep -u "$(id -u)" -x cinnamon | head -1); export DISPLAY=:0; export DBUS_SESSION_BUS_ADDRESS=$(tr "\000" "\n" < /proc/$pid/environ | sed -n "s/^DBUS_SESSION_BUS_ADDRESS=//p");'
if [[ ${1-} == rapide ]]; then
    "${ssh[@]}" "$session gsettings get org.nemo.plugins disabled-extensions; xdotool search --onlyvisible --class '[Nn]emo' getwindowname %@ || true"
    exit
fi
run standard-1
run standard-2
repo="$b/repo/overlay"
tar -C "$repo" -cf - usr/local/bin/lesbin-desktop-profile usr/share/lesbin/control/light-conky.conf usr/share/lesbin/control/light-conky.desktop |
    "${ssh[@]}" 'sudo tar -xf - -C /'
"${ssh[@]}" "$session /usr/local/bin/lesbin-desktop-profile leger" > "$p/activation-profil.log"
run leger-1
run leger-2
"${ssh[@]}" "$session /usr/local/bin/lesbin-desktop-profile standard" > "$p/retour-profil.log"
