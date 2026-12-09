#!/usr/bin/env bash
# VM de test sans accès aux disques ou aux services de l’hôte.
set -euo pipefail
base=/2tb/anasoft/LesBin/0.15
tool="$base/build/outils/usr"
iso=$(realpath -e -- "$1")
name=$2
mode=$3
port=$4
[[ "$name" =~ ^[a-zA-Z0-9_-]+$ && "$port" =~ ^[0-9]{4,5}$ ]]
run="$base/preuves/vm-$name"
mkdir -p "$run"
export LD_LIBRARY_PATH="$tool/lib"
qemu="$tool/bin/qemu-system-x86_64"
firmware=()
if [[ $mode == uefi ]]; then
    fd="$tool/share/edk2/x64"
    [[ -e "$run/vars.fd" ]] || cp "$fd/OVMF_VARS.4m.fd" "$run/vars.fd"
    firmware=(-drive "if=pflash,format=raw,readonly=on,file=$fd/OVMF_CODE.4m.fd"
              -drive "if=pflash,format=raw,file=$run/vars.fd")
elif [[ $mode != bios ]]; then
    exit 2
fi
disk=()
if [[ ${5-} == install || ${5-} == installed ]]; then
    [[ -f "$run/test.qcow2" ]] || "$tool/bin/qemu-img" create -f qcow2 "$run/test.qcow2" 45G
    disk=(-drive "file=$run/test.qcow2,if=virtio,format=qcow2")
fi
media=(-drive "file=$iso,format=raw,if=none,id=live,readonly=on,media=disk"
       -device usb-ehci -device usb-storage,drive=live,bootindex=1)
[[ ${5-} != installed ]] || media=()
ram=${LESBIN_VM_RAM:-8192}
cpus=${LESBIN_VM_CPUS:-6}
[[ $ram =~ ^[0-9]{4,5}$ && $cpus =~ ^[1-8]$ ]]
cpu=max
if [[ ${LESBIN_VM_AVX:-on} == off ]]; then
    cpu=max,avx=off,avx2=off
fi
case ${LESBIN_VM_VIDEO:-std} in
    std) video=(-vga std) ;;
    virtio) video=(-vga none -device virtio-vga) ;;
    *) exit 2 ;;
esac
phase=${5:-live}
media_source=$iso
if [[ $phase == installed ]]; then
    media_source="$run/test.qcow2"
fi
printf '%s\t%s\t%s\t%s\n' "$(date -Ins)" "$mode" "$media_source" "$phase" >>"$run/demarrages.tsv"
exec "$qemu" -L "$tool/share/qemu" -machine q35 -accel tcg,thread=multi -cpu "$cpu" -smp "$cpus" -m "$ram" \
    "${firmware[@]}" "${disk[@]}" "${media[@]}" -smbios type=1,serial=lesbin-ssh-test "${video[@]}" \
    -nic "user,model=e1000,hostfwd=tcp:127.0.0.1:$port-:22" -display none \
    -qmp "unix:$run/qmp,server=on,wait=off" -serial "file:$run/serial.log" \
    -audiodev none,id=audio -device ich9-intel-hda -device hda-duplex,audiodev=audio \
    >>"$run/qemu.log" 2>&1
