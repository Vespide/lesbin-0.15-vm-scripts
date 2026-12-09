#!/usr/bin/env bash
# End-to-end sur une installation live de test. L'archive locale vient d'APT.
set -euo pipefail
test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
grep -q 'root=live:' /proc/cmdline
test "$(id -u)" -ne 0
dir=$(mktemp -d /tmp/lesbin-deb-test.XXXXXX)
chmod 755 "$dir"
podman info --format 'Rootless={{.Host.Security.Rootless}}' | grep -Fx Rootless=true
if ! podman container exists ubuntu-deb; then
    distrobox create --yes --name ubuntu-deb --image docker.io/library/ubuntu:24.04
fi
distrobox enter ubuntu-deb -- sh -euc 'sudo apt-get update; cd "$1"; apt-get download hello' sh "$dir"
set -- "$dir"/hello_*_amd64.deb
test "$#" = 1
test -s "$1"
sha256sum "$1"
deb-install "$1"
distrobox enter ubuntu-deb -- sh -ec 'dpkg-query -W hello; command -v hello; hello'
echo 'PASS .deb Ubuntu APT'
xbps-query -L
# Réponse à la confirmation d'installation XBPS dans cette VM de test.
printf 'y\n' | deb-install --native "$1"
xbps-query -p pkgver hello
/usr/bin/hello
echo 'PASS .deb natif XBPS'
