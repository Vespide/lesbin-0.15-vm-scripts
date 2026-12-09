#!/usr/bin/env bash
# Test indépendant de la voie XBPS, avec un paquet issu des index APT Ubuntu.
set -euo pipefail
test "$(sudo cat /sys/class/dmi/id/product_serial)" = lesbin-ssh-test
grep -q 'root=live:' /proc/cmdline
test "$(id -u)" -ne 0
dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
sha=$(podman exec -u 0 ubuntu-deb sh -euc '
    d=$(mktemp -d)
    trap "rm -rf -- \"$d\"" EXIT
    cd "$d"
    apt-cache policy hello >&2
    apt-get download hello >&2
    set -- ./hello_*_amd64.deb
    test "$#" -eq 1
    test -s "$1"
    sha256sum "$1" | cut -d" " -f1
    cp "$1" /tmp/lesbin-native-hello.deb
')
podman cp ubuntu-deb:/tmp/lesbin-native-hello.deb "$dir/hello.deb"
printf '%s  %s\n' "$sha" "$dir/hello.deb" | sha256sum -c
echo 'BEGIN .deb natif XBPS'
printf 'y\n' | deb-install --native "$dir/hello.deb"
xbps-query -p pkgver hello
/usr/bin/hello
echo 'PASS .deb natif XBPS'
