#!/usr/bin/env bash
set -u
d=$(dirname -- "$(realpath -e -- "$0")")
root=/2tb/anasoft/LesBin/0.15
name=$1; port=$2; p="$root/preuves/vm-$name"
mkdir -p "$p"
ssh=("$d/ssh-vm.sh" "$port" anon)
for i in {1..120}; do
    if "${ssh[@]}" 'grep -Fx '''VERSION_ID="0.15"''' /etc/os-release' >/dev/null 2>&1; then
        break
    fi
    sleep 2
done
for script in test-restauration-vm.sh test-deb-vm.sh; do
    "${ssh[@]}" "umask 077; cat > /tmp/$script" < "$d/$script" || exit 1
done
"${ssh[@]}" 'sudo bash /tmp/test-restauration-vm.sh' > "$p/restauration.log" 2>&1 &
check1=$!
"${ssh[@]}" 'bash /tmp/test-deb-vm.sh' > "$p/deb.log" 2>&1 &
check2=$!
wait "$check1"; code1=$?
wait "$check2"; code2=$?
printf 'test\tcode\tlog\nrestauration\t%s\trestauration.log\ndeb\t%s\tdeb.log\n' "$code1" "$code2" > "$p/transactions.tsv"
