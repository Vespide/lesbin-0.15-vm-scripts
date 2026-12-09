#!/usr/bin/env bash
# Contrôles supplémentaires uniquement dans le compte éphémère de la VM 0.14.
set -euo pipefail
d=$(dirname -- "$(realpath -e -- "$0")")
b=/2tb/anasoft/LesBin/0.15
port=${1:-22015}
name=${2:-base}
p="$b/preuves/vm-$name"
mkdir -p "$p"
ssh=("$d/ssh-vm.sh" "$port" anon)
for i in {1..120}; do
    if [[ "$name" == base && ! -s "$p/retour-profil.log" ]]; then
        sleep 2
        continue
    fi
    if "${ssh[@]}" 'test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test && DISPLAY=:0 xprop -root _NET_SUPPORTING_WM_CHECK | grep -q "window id #"'; then
        break
    fi
    sleep 2
done
"${ssh[@]}" 'cat > /tmp/lesbin-mesures.py' < "$d/mesurer-session.py"
"${ssh[@]}" 'bash -s' <<'GUEST' >"$p/nemo-isole.tsv"
set -euo pipefail
test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
pid=$(pgrep -u "$(id -u)" -x cinnamon | head -1)
export DISPLAY=:0
export DBUS_SESSION_BUS_ADDRESS=$(tr '\000' '\n' < "/proc/$pid/environ" | sed -n "s/^DBUS_SESSION_BUS_ADDRESS=//p")
extension=/usr/share/nemo-python/extensions/lesbin-sidebar.py
backup=/tmp/lesbin-sidebar.py.test-original
initial=$(gsettings get org.nemo.preferences show-image-thumbnails)
cleanup() {
    if [ -f "$backup" ]; then sudo mv -- "$backup" "$extension"; fi
    gsettings set org.nemo.preferences show-image-thumbnails "$initial"
}
trap cleanup EXIT
nemo --quit >/dev/null 2>&1 || true
python3 -B /tmp/lesbin-mesures.py extension-active --rapide
nemo --quit >/dev/null 2>&1 || true
test -f "$extension"
sudo mv -- "$extension" "$backup"
python3 -B /tmp/lesbin-mesures.py extension-écartée --rapide
nemo --quit >/dev/null 2>&1 || true
sudo mv -- "$backup" "$extension"
gsettings set org.nemo.preferences show-image-thumbnails never
python3 -B /tmp/lesbin-mesures.py miniatures-désactivées --rapide
GUEST
