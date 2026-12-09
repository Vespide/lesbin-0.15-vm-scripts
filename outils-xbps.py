#!/usr/bin/env python3
"""Extrait dans un espace privé les paquets XBPS vérifiés, sans les installer."""
import hashlib
import pathlib
import subprocess
import sys
import tarfile
from concurrent.futures import ThreadPoolExecutor

root = pathlib.Path('/2tb/anasoft/LesBin/0.15/build/outils')
cache = root / 'archives'
cache.mkdir(parents=True, exist_ok=True)

def get(package):
    properties = subprocess.check_output(
        ['xbps-query', '-r', root.parent / 'index', '-i', '--repository=https://repo-default.voidlinux.org/current', '-p', 'pkgver,architecture,repository,filename-sha256', package],
        text=True).splitlines()
    version, arch, repo, expected = properties
    path = cache / f'{version}.{arch}.xbps'
    if not path.exists():
        part = path.with_suffix('.part')
        subprocess.run(['curl', '-fsSL', '--retry', '2', '--max-time', '180', '-o', part,
                        f'{repo}/{path.name}'], check=True)
        part.rename(path)
    with path.open('rb') as handle:
        if hashlib.file_digest(handle, 'sha256').hexdigest() != expected:
            raise ValueError(f'SHA-256 incorrect : {path}')
    return path

with ThreadPoolExecutor(max_workers=5) as pool:
    jobs = {name: pool.submit(get, name) for name in dict.fromkeys(sys.argv[1:])}
    paths = []
    for name, result in jobs.items():
        try:
            paths.append(result.result())
        except (ValueError, subprocess.SubprocessError) as error:
            print(f"{name}: {error}", file=sys.stderr)
for path in paths:
    with tarfile.open(path) as archive:
        archive.extractall(root, members=(item for item in archive if
                           item.name.removeprefix('./').startswith('usr/')), filter='data')
    print(path.name)
