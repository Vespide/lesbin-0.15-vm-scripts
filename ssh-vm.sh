#!/usr/bin/env bash
# Identifiants publics de l'image live, valables uniquement sur le port VM local.
set -euo pipefail
b=/2tb/anasoft/LesBin/0.15
port=$1; guest=$2; shift 2
[[ $port =~ ^[0-9]{4,5}$ && $guest =~ ^[a-zA-Z0-9_-]+$ ]]
if [[ $guest == anon ]]; then
    export SSHPASS=voidlinux
fi
exec "$b/build/outils/usr/bin/sshpass" -e ssh -o ConnectTimeout=5 \
    -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$b/preuves/vm-keys-$port" \
    -p "$port" "$guest@127.0.0.1" "$@"
