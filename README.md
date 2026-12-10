# LesBin 0.15 VM test harnesses

Scripts used to build, boot, install and inspect LesBin 0.15 inside QEMU, plus
the readers that turn the captured evidence into the delivery tables. They are
companions to the main repository (<https://github.com/Vespide/LesBin>), not
part of the image: nothing here is installed on a user's system.

Every script targets **test virtual machines only**. They are written against
one host layout and will not run as-is elsewhere; see *Requirements*.

## Safety rules the scripts follow

- The guest is identified by `-smbios type=1,serial=lesbin-ssh-test` and most
  scripts refuse to act unless `/sys/class/dmi/id/product_serial` reports that
  value.
- Calamares drivers also require `root=live:` on the kernel command line, so
  they cannot drive an installed system by mistake.
- Calamares is only allowed to touch `/dev/vda`, and the driver checks its exact
  size (48 318 382 080 bytes, 45 GiB) before the first click.
- Test disks are qcow2 files created for the run. No script writes to a host
  block device; offline verification uses NBD in read-only mode and read-only
  mounts.
- `bios-credential`, `reprise-uefi-credential` and the like are **not** in this
  repository: they are generated per run and listed in `.gitignore`.

## Requirements

- A Void Linux host with `qemu-system-x86_64` (11.x), `qemu-img`, `sshpass`,
  `xdotool`, `xauth`, ImageMagick (`convert`, `import`), `nbd` and `sfdisk`.
- The LesBin build tree at `/2tb/anasoft/LesBin/0.15`, with the QEMU, OVMF and
  `sshpass` copies the build produced under `build/outils/usr`. Paths are
  absolute in the scripts; change `root=`/`base=` at the top to relocate.
- A built ISO. The 0.15 image checksum is
  `f7832aef5846f69fad793795641e4f565df79b536456d4dde361ac2c466db6af`.

## Starting and entering a VM

    ./vm.sh <iso> <name> <bios|uefi> <port> [install]

`vm.sh` boots the ISO (plus a fresh 45 GiB qcow2 when the fifth argument is
`install`), forwards guest port 22 to `127.0.0.1:<port>`, exposes a QMP socket
and a serial log under `preuves/vm-<name>/`. `LESBIN_VM_RAM`,
`LESBIN_VM_CPUS`, `LESBIN_VM_AVX` and `LESBIN_VM_VIDEO` tune the run.

    ./ssh-vm.sh <port> anon            # live session, password documented on the image
    ./ssh-vm.sh <port> lesbintest      # installed session, password in the credential file

## Driving Calamares

`calamares-bios.sh` and `calamares-reprise-uefi.sh` start a private Xvfb display
inside the guest, launch `lesbin-install -d` there, and expose `start`, `next`,
`users`, `click <x> <y>`, `key <key>`, `type <text>`, `capture <name>` and
`log`. They are the two halves of the same idea: BIOS/MBR on one side,
UEFI/GPT on the other, each with its own guard.

`lancer-calamares-vm.sh` is the simpler variant that starts Calamares on the
live session's own display `:0`.

`gui9.py` drives the screen from the host through the QMP socket instead:
`click:X,Y`, `dbl:X,Y`, `rclick:X,Y`, `key:<key>`, `type:<text>`, `wait:<s>`,
`shot:<name>`. It is the tool to reach for when no SSH access is possible yet.

## Verifying what was installed

| Script | What it establishes |
|---|---|
| `probe-installee-uefi.sh` | Booted from disk in UEFI: runit as PID 1, `/` on `/dev/vda2` ext4, Limine, five Polkit actions, five Cinnamon modules, no live media |
| `verifier-installee-bios.sh` | Same disk inspected offline through read-only NBD: partition table, Limine in the MBR, package set, no `__pycache__` |
| `valider-live.sh`, `valider-finale.sh` | Read-only checks on the live session, then exact-version checks on the delivered tree |
| `test-gtk.py` | Exercises the five control-centre modules on a private Xvfb |

## Savepoints and restore

`preparer-savepoint-systeme-vm.sh`, `test-restauration-vm.sh`,
`restaurer-systeme-installe-vm.sh` and `enchainer-restauration-uefi.sh`
create a real savepoint on the installed guest, destroy or clone its disk, then
restore it from a rescue live medium and re-boot the restored system. The chain
script waits for the guest transactions to finish before cloning
(`qemu-img create -b`), so the clone is taken from a quiesced disk.

## Packages, session and reports

- `test-deb-vm.sh`, `test-deb-natif-vm.sh`, `test-deb-apt-installee-vm.sh` —
  the three `.deb` routes: live, native XBPS path, and inside an installed
  Ubuntu container with rootless Podman.
- `comparer-vm.sh`, `mesurer-session.py`, `isoler-nemo-vm.sh` — Cinnamon/Nemo
  and session measurements, taken in a VM and reported as VM results only.
- `outils-xbps.py` — extracts verified XBPS packages into a private directory
  without installing them on the host.
- `construire-iso.py` — rebuilds the 0.14 medium from void-mklive.
- `comparatif.py`, `livrer-rapport.py` — turn the evidence under `preuves/`
  into the delivery tables; they read only what is on disk.
- `qmp.py`, `capture-png.py` — small QMP and screenshot helpers.

## What these scripts do not prove

Virtual hardware is not real hardware. No script here can qualify a Bluetooth
radio, an NVIDIA/DKMS update, a game's Vulkan behaviour, an SMB share or a
printer, and results captured in a VM are reported as VM results.
