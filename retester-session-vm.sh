#!/usr/bin/env bash
set -u
d=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
p="$root/preuves/vm-$1"
ssh=("$d/ssh-vm.sh" "$2" "${3:-anon}")
printf 'test\tétat\tpreuve\n' >"$p/session-retest.tsv"
session='pid=$(pgrep -u "$(id -u)" -x cinnamon | head -1); test -n "$pid" || exit 1; export DISPLAY=:0; for k in DBUS_SESSION_BUS_ADDRESS XAUTHORITY XDG_RUNTIME_DIR; do v=$(tr "\000" "\n" < /proc/$pid/environ | sed -n "s/^$k=//p"); [ -n "$v" ] && export "$k=$v"; done;'
for i in {1..100}; do
    if "${ssh[@]}" "$session pgrep -ax cinnamon && xprop -root _NET_SUPPORTING_WM_CHECK | grep 'window id #'" >"$p/cinnamon-retest.txt" 2>&1; then
        printf 'cinnamon\tPASS\tcinnamon-retest.txt\n' >>"$p/session-retest.tsv"
        break
    fi
    sleep 2
done
if ! grep -q '^cinnamon' "$p/session-retest.tsv"; then
    printf 'cinnamon\tFAIL\tcinnamon-retest.txt\n' >>"$p/session-retest.tsv"
fi
if "${ssh[@]}" "$session pactl info && pactl list short sinks | grep ." >"$p/audio-retest.txt" 2>&1; then
    printf 'audio\tPASS\taudio-retest.txt\n' >>"$p/session-retest.tsv"
else
    printf 'audio\tFAIL\taudio-retest.txt\n' >>"$p/session-retest.tsv"
fi
