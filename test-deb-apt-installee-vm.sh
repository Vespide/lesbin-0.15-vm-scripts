#!/usr/bin/env bash
# Vérifie Ubuntu 24.04, Podman rootless et l’exécution du paquet installé.
set -euo pipefail
test "$(hostname)" = lesbin-uefi-test
test "$(id -un)" = lesbintest
test "$(findmnt -rn -o SOURCE /)" = /dev/vda2
test -d /sys/firmware/efi
grep -Fx 'VERSION_ID="0.15"' /etc/os-release
test -w "$HOME"
test ! -e "$HOME/.cache" || test -w "$HOME/.cache"
podman info --format 'Rootless={{.Host.Security.Rootless}}' | grep -Fx Rootless=true
dir=$(mktemp -d /tmp/lesbin-deb-apt.XXXXXX)
trap 'rm -rf -- "$dir"' EXIT
chmod 755 "$dir"
podman run --rm --volume "$dir:/deb:rw" docker.io/library/ubuntu:24.04     sh -euc 'apt-get update; cd /deb; apt-cache policy hello; apt-get download hello'
set -- "$dir"/hello_*_amd64.deb
test "$#" -eq 1
test -s "$1"
sha256sum "$1"
deb-install "$1"
distrobox enter ubuntu-deb -- sh -euc '
    . /etc/os-release
    test "$ID" = ubuntu
    test "$VERSION_ID" = 24.04
    dpkg-query -W hello
    command -v hello
    hello
'
echo 'PASS .deb Ubuntu APT'
