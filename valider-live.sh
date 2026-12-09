#!/usr/bin/env bash
# Tests de lecture et contrôles de garde-fous sur une VM candidate.
set -u
here=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
name=$1
port=$2
[[ $name =~ ^[a-zA-Z0-9_-]+$ && $port =~ ^[0-9]{4,5}$ ]] || exit 2
out="$root/preuves/vm-$name"
ssh=("$here/ssh-vm.sh" "$port" anon)
printf 'test\tétat\tpreuve\n' > "$out/validation.tsv"
probe="grep -Fx 'VERSION_ID=\"0.15\"' /etc/os-release"
if [[ ${3-} == precandidate ]]; then
    probe='grep -Fx ID=void /etc/os-release && test -x /usr/libexec/lesbin/kernel'
fi
for second in {1..300}; do
    if "${ssh[@]}" "$probe" >>"$out/ssh-attente.log" 2>&1; then
        printf 'live-ssh\tPASS\tos-release.txt\n' >> "$out/validation.tsv"
        break
    fi
    sleep 2
done
if ! rg -q $'^live-ssh\tPASS' "$out/validation.tsv"; then
    printf 'live-ssh\tFAIL\tssh-attente.log\n' >> "$out/validation.tsv"
    exit 1
fi
test_case() {
    local id=$1 command=$2 code
    "${ssh[@]}" "$command" >"$out/$id.txt" 2>&1
    code=$?
    printf '%s\t%s\t%s\n' "$id" "$(if (( code == 0 )); then echo PASS; else echo FAIL; fi)" "$id.txt" >> "$out/validation.tsv"
}
session='pid=$(pgrep -u "$(id -u)" -x cinnamon | head -1); export DISPLAY=:0; export DBUS_SESSION_BUS_ADDRESS=$(tr "\000" "\n" < /proc/$pid/environ | sed -n "s/^DBUS_SESSION_BUS_ADDRESS=//p");'
test_case os-release "cat /etc/os-release; grep -Fx ID=void /etc/os-release && grep -Fx 'VERSION_ID=\"0.15\"' /etc/os-release"
test_case runit 'test "$(cat /proc/1/comm)" = runit && sudo sv status lightdm NetworkManager dbus'
test_case cinnamon "$session pgrep -ax cinnamon && xprop -root _NET_SUPPORTING_WM_CHECK"
test_case reseau 'ip -brief addr; ip route | grep "^default"'
test_case audio "$session pactl info && pactl list short sinks | grep ."
test_case policy 'n=$(pkaction | grep -c "^org.lesbin.control."); printf "%s actions\n" "$n"; test "$n" = 5'
for feature in savepoints kernel limine driver gaming; do
    test_case "$feature" "test -x /usr/libexec/lesbin/$feature && /usr/bin/python3 -I /usr/libexec/lesbin/dispatch.py user $feature"
done
test_case iso-live-protegee 'sudo /usr/libexec/lesbin/kernel install linux6.18 > /tmp/lesbin-refus.json; code=$?; cat /tmp/lesbin-refus.json; test "$code" -ne 0 && grep -q "installation LesBin" /tmp/lesbin-refus.json'
test_case api-ui 'set -e; for feature in savepoints kernel limine driver gaming; do test -f /usr/share/cinnamon/cinnamon-settings/modules/cs_lesbin_$feature.py; done; command -v cinnamon-settings'
test_case agents 'set -e; for cmd in claude rea graphify; do command -v "$cmd"; done; claude --version; rea --version; graphify --version'
test_case steam-paquets 'set -e; for p in steam vulkan-loader vulkan-loader-32bit; do xbps-query -p pkgver "$p"; done'
test_case deb-fichiers 'set -e; command -v deb-install; command -v xdeb; command -v distrobox; xdg-mime query default application/vnd.debian.binary-package | grep "^deb-install.desktop$"'
cat "$out/validation.tsv"
