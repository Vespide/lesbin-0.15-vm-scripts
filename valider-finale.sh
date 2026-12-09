#!/usr/bin/env bash
# Contrôles version exacte. Les scripts sont livrés au guest en tant que fichiers.
set -u
d=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
name=$1; port=$2
p="$root/preuves/vm-$name"
mkdir -p "$p"
ssh=("$d/ssh-vm.sh" "$port" anon)
"$d/valider-live.sh" "$name" "$port"
[[ "$name" == finale-uefi || "$name" == uefi-install ]] || exit 0
for script in test-restauration-vm.sh test-deb-vm.sh; do
    "${ssh[@]}" "umask 077; cat > /tmp/$script" < "$d/$script"
done
"${ssh[@]}" 'sudo bash /tmp/test-restauration-vm.sh' > "$p/restauration.log" 2>&1 &
check1=$!
"${ssh[@]}" 'bash /tmp/test-deb-vm.sh' > "$p/deb.log" 2>&1 &
check2=$!
wait "$check1"; code1=$?
wait "$check2"; code2=$?
printf 'test\tcode\tlog\nrestauration\t%s\trestauration.log\ndeb\t%s\tdeb.log\n' "$code1" "$code2" > "$p/transactions.tsv"
