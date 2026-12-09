#!/usr/bin/env python3
"""Reconstruit dans /2tb le média void-mklive 0.14 sans montages ni privilèges hôte."""
import argparse
import fcntl
import hashlib
import json
import os
import plistlib
import re
import shutil
import stat
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--base-commit', default='6e7815d')
parser.add_argument('--compression', choices=('xz', 'zstd'), default='xz')
parser.add_argument('--reprendre-racine', action='store_true',
                    help='réutiliser la précédente copie ext4 vérifiée de cette reconstruction')
parser.add_argument('--dossier-sortie', type=Path,
                    help='dossier destiné à une nouvelle candidate, sans remplacer la livraison')
parser.add_argument('--zstd-xbps', type=Path,
                    help='racine XBPS isolée contenant Zstandard installé depuis le dépôt signé')
args = parser.parse_args()
base = Path('/2tb/anasoft/LesBin')
work = base/'0.15'
repo = work/'repo'
build = work/'build'
delivery = args.dossier_sortie.resolve() if args.dossier_sortie else work/'livraison'
evidence = delivery/'preuves' if args.dossier_sortie else work/'preuves'
iso = base/'lesbin-0.14-x86_64.iso'
candidate = delivery/'lesbin-0.15-x86_64.iso'
tools = build/'outils/usr'
image = build/'ancien-rootfs/LiveOS/rootfs.img'
root = build/'remaster-root'
staging = root/'LiveOS/rootfs.img'
bootenv = {**os.environ, 'LD_LIBRARY_PATH': str(tools/'lib')}
xorriso = tools/'bin/xorriso'
sha = hashlib.sha256


def cmd(*parts, **kwargs):
    print('+', ' '.join(map(str, parts)), flush=True)
    return subprocess.run(parts, check=True, **kwargs)


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def integrity(source):
    if source.is_symlink():
        return sha(os.readlink(source).encode()).hexdigest()
    return digest(source)


def quote(path):
    value = str(path)
    if any(char in value for char in '\r\n"'):
        raise ValueError(f'Chemin debugfs invalide : {value}')
    return '"' + value + '"'


def debug(command, img, **kwargs):
    return subprocess.run(['debugfs', '-R', command, img], check=True,
                          capture_output=True, **kwargs)


def loader_report(media, target):
    with target.open('wb') as stream:
        cmd(xorriso, '-indev', media, '-report_el_torito', 'plain',
            '-report_system_area', 'plain', env=bootenv, stdout=stream, stderr=subprocess.STDOUT)
    result = target.read_text(errors='replace')
    if not ('LESBIN_LIVE' in result and re.search(r'boot img.*BIOS', result) and
            re.search(r'boot img.*UEFI', result)):
        raise ValueError(f'Tables d’amorçage BIOS/UEFI incomplètes pour {media}')


def zstd_files(root, scratch):
    """Importe uniquement les fichiers du paquet et sa transaction XBPS."""
    database = root/'var/db/xbps'
    packages = list(database.glob('pkgdb-*.plist'))
    if len(packages) != 1:
        raise ValueError(f'Base XBPS ambigüe : {database}')
    db = packages[0]
    original = scratch/db.name
    original.unlink(missing_ok=True)
    debug(f'dump /var/db/xbps/{db.name} {quote(original)}', image)
    before = plistlib.loads(original.read_bytes())
    after = plistlib.loads(db.read_bytes())
    package = after.pop('zstd', {})
    if before != after or package.get('state') != 'installed':
        raise ValueError('La transaction isolée doit ajouter uniquement Zstandard.')
    manifest = database/'.zstd-files.plist'
    lists = plistlib.loads(manifest.read_bytes())
    files = {f'/var/db/xbps/{db.name}': db, '/var/db/xbps/.zstd-files.plist': manifest}
    for category in ('files', 'links'):
        for entry in lists.get(category, []):
            target = Path(entry['file'])
            if not target.is_absolute() or '..' in target.parts:
                raise ValueError(f'Chemin de paquet invalide : {target}')
            source = root/target.relative_to('/')
            if category == 'files' and (not source.is_file() or source.is_symlink() or
                                        digest(source) != entry['sha256']):
                raise ValueError(f'Empreinte de paquet invalide : {target}')
            if category == 'links' and (not source.is_symlink() or
                                        os.path.normpath(target.parent/os.readlink(source)) != entry['target']):
                raise ValueError(f'Lien de paquet invalide : {target}')
            files[str(target)] = source
    return files


def main():
    if candidate.exists():
        raise FileExistsError(candidate)
    delivery.mkdir(parents=True, exist_ok=True)
    evidence.mkdir(parents=True, exist_ok=True)
    if digest(iso) != (base/'lesbin-0.14-x86_64.iso.sha256').read_text().split()[0]:
        raise ValueError('Image de base 0.14 différente de son empreinte publiée localement.')
    version = subprocess.check_output(['git', '-C', repo, 'rev-parse', 'HEAD'], text=True).strip()
    changes = subprocess.check_output(['git', '-C', repo, 'diff', '--name-only', '-z',
                                       args.base_commit, version, '--', 'overlay']).decode().split('\0')
    source_paths = {'/' + change.removeprefix('overlay/'): change for change in changes if change}
    source_paths['/etc/os-release'] = 'lesbin-os-release'
    source_paths['/usr/lib/os-release'] = 'lesbin-os-release'
    exported = build/('git-'+version[:12])
    exported.mkdir(exist_ok=True)
    files = {}
    for number, (target, path) in enumerate(sorted(source_paths.items())):
        gitmode = subprocess.check_output(['git','-C',repo,'ls-tree',version,'--',path],text=True).split()[0]
        if gitmode not in ('100644','100755'):
            raise ValueError(f'Type Git non pris en charge : {path}')
        export = exported/str(number)
        export.write_bytes(subprocess.check_output(['git','-C',repo,'show',f'{version}:{path}']))
        export.chmod(int(gitmode[-3:],8))
        files[target] = export
    if args.zstd_xbps:
        files.update(zstd_files(args.zstd_xbps.resolve(), exported))
    root.mkdir(exist_ok=True)
    staging.parent.mkdir(exist_ok=True)
    if args.reprendre_racine:
        if not staging.is_file() or not (work/'preuves/overlay-rootfs.log').is_file():
            raise ValueError('Copie ext4 vérifiée introuvable.')
    else:
        if staging.exists():
            staging.unlink()
        cmd('cp', '--reflink=auto', '--sparse=always', '--', image, staging)

    # debugfs travaille sur la copie ext4, pas sur un périphérique bloc.
    directories = {parent for destination in files for parent in Path(destination).parents if parent != Path('/')}
    statements = [f'mkdir {quote(directory)}' for directory in sorted(directories, key=lambda p: len(p.parts))
                  if 'Inode:' not in debug('stat '+quote(directory), staging).stdout.decode(errors='replace')]
    for target, source in sorted(files.items()):
        if 'Inode:' in debug('stat '+quote(target), staging).stdout.decode(errors='replace'):
            statements.append(f'rm {quote(target)}')
        if source.is_symlink():
            statements.append(f'symlink {quote(target)} {quote(os.readlink(source))}')
            statements += [f'set_inode_field {quote(target)} uid 0',
                           f'set_inode_field {quote(target)} gid 0']
            continue
        mode = stat.S_IMODE(source.stat().st_mode) & 0o755
        statements += [f'write {quote(source)} {quote(target)}',
                       f'set_inode_field {quote(target)} mode 0{0o100000 | mode:o}',
                       f'set_inode_field {quote(target)} uid 0', f'set_inode_field {quote(target)} gid 0']
    plan = build/'debugfs-operations.txt'
    plan.write_text('\n'.join(statements)+'\n')
    with (evidence/'overlay-rootfs.log').open('wb') as log:
        cmd('debugfs', '-w', '-f', plan, staging, stdout=log, stderr=subprocess.STDOUT)
    with tempfile.TemporaryDirectory(dir=build, prefix='verification-') as tmp:
        tmp = Path(tmp)
        for target, source in sorted(files.items()):
            if source.is_symlink():
                info = debug(f'stat {quote(target)}', staging).stdout.decode(errors='replace')
                if f'Fast link dest: "{os.readlink(source)}"' not in info:
                    raise ValueError(f'Vérification du lien échouée : {target}')
                continue
            actual = tmp/'file'
            actual.unlink(missing_ok=True)
            debug(f'dump {quote(target)} {quote(actual)}', staging)
            if not actual.exists() or digest(actual) != digest(source):
                raise ValueError(f'Vérification du contenu échouée : {target}')
        listing = debug('ls /var/db/xbps', staging).stdout.decode()
        match = re.search(r'pkgdb-[0-9.]+\.plist', listing)
        if not match:
            raise ValueError('Base XBPS du live introuvable.')
        plist = tmp/'paquets.plist'
        debug(f'dump /var/db/xbps/{match[0]} {quote(plist)}', staging)
        with plist.open('rb') as stream:
            packages = plistlib.load(stream)
    (delivery/'manifeste-paquets.tsv').write_text('paquet\tversion\tarchitecture\n' + ''.join(
        f'{key}\t{data.get("pkgver", "")}\t{data.get("architecture", "")}\n'
        for key, data in sorted(packages.items()) if isinstance(data, dict) and 'pkgver' in data))
    (delivery/'manifeste-overlay.tsv').write_text('chemin\tsha256\n'+''.join(
        f'{target}\t{integrity(source)}\n' for target, source in sorted(files.items())))
    cmd('e2fsck', '-fn', staging)
    squash = build/'squashfs-0.15.img'
    squash.unlink(missing_ok=True)
    # void-mklive utilise une image ext4 contenue dans le SquashFS.
    compression = ['-Xcompression-level', '9'] if args.compression == 'zstd' else []
    cmd('mksquashfs', root, squash, '-comp', args.compression, '-b', '131072',
        '-processors', '6', '-mem', '2048M', '-all-root', '-noappend', '-no-progress', *compression)
    loader_report(iso, evidence/'amorçage-0.14.txt')
    labels = build/'labels'
    labels.mkdir(exist_ok=True)
    boot_changes = []
    for short in ('boot/grub/grub_void.cfg', 'boot/isolinux/isolinux.cfg'):
        path = labels/Path(short).name
        original = (build/'base-iso'/short).read_text()
        path.write_text(original.replace('LesBin 0.14', 'LesBin 0.15'))
        boot_changes += ['-map', path, '/'+short]
    temporary = candidate.with_suffix('.iso.part')
    if temporary.exists():
        temporary.unlink()
    cmd(xorriso, '-indev', iso, '-outdev', temporary, '-boot_image', 'any', 'replay',
        '-overwrite', 'on', '-compliance', 'iso_9660_level=3', '-map', squash, '/LiveOS/squashfs.img', *boot_changes,
        '-volid', 'LESBIN_LIVE', '-commit', '-end', env=bootenv)
    loader_report(temporary, evidence/'amorçage-0.15.txt')
    temporary.rename(candidate)
    fingerprint = digest(candidate)
    (delivery/(candidate.name+'.sha256')).write_text(f'{fingerprint}  {candidate.name}\n')
    (delivery/'iso.json').write_text(json.dumps({'fichier': candidate.name, 'octets': candidate.stat().st_size,
                                                'sha256': fingerprint, 'commit': version,
                                                'iso_base': iso.name,
                                                'pipeline': 'remaster void-mklive', 'squashfs': args.compression}, indent=2)+'\n')
    print(candidate, candidate.stat().st_size, fingerprint, flush=True)


with (build/'.build.lock').open('a') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    main()
