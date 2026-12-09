#!/usr/bin/env python3
"""Mesures Cinnamon/Nemo exécutées dans la VM sous le compte de test."""
import csv
import os
import pathlib
import struct
import subprocess
import sys
import time
import zlib

root = pathlib.Path.home()/'.cache/lesbin-mesures'
root.mkdir(parents=True, exist_ok=True)
os.environ['DISPLAY'] = ':0'
uid = os.getuid()
names = ('cinnamon', 'nemo', 'nemo-desktop', 'conky')
clock = os.sysconf('SC_CLK_TCK')

def session_env():
    for comm in pathlib.Path('/proc').glob('[0-9]*/comm'):
        try:
            if comm.stat().st_uid != uid or comm.read_text().strip() != 'cinnamon':
                continue
            items = (comm.parent/'environ').read_bytes().split(b'\x00')
            for item in items:
                key, sep, value = item.partition(b'=')
                if sep and key in (b'DISPLAY', b'XAUTHORITY', b'DBUS_SESSION_BUS_ADDRESS', b'XDG_RUNTIME_DIR'):
                    os.environ[key.decode()] = value.decode()
            return
        except OSError:
            continue


def tasks():
    records = {}
    for stat in pathlib.Path('/proc').glob('[0-9]*/stat'):
        try:
            if stat.parent.stat().st_uid != uid:
                continue
            line = stat.read_text()
            _, tail = line.rsplit(')', 1)
            name = line.partition('(')[2].rsplit(')', 1)[0]
            if name not in names:
                continue
            fields = tail.split()
            pss = next(int(row.split()[1]) for row in (stat.parent/'smaps_rollup').read_text().splitlines()
                       if row.startswith('Pss:'))
            records[(name, stat.parent.name, fields[19])] = (pss, int(fields[11])+int(fields[12]))
        except (OSError, StopIteration, ValueError):
            continue
    return records


def measure(stage, run):
    before_time = time.monotonic()
    before = tasks()
    time.sleep(2)
    after = tasks()
    elapsed = time.monotonic() - before_time
    for name in names:
        rows = [key for key in after if key[0] == name]
        ticks = sum(after[key][1] - before.get(key, after[key])[1] for key in rows)
        writer.writerow([run, stage, name, len(rows), sum(after[key][0] for key in rows),
                         round(ticks / clock / elapsed * 100, 2), ''])


def xorg():
    result = subprocess.run(['xprop', '-root', '_NET_SUPPORTING_WM_CHECK'], capture_output=True, text=True)
    return result.returncode == 0 and '0x' in result.stdout and bool(tasks())


def chunk(kind, raw):
    return struct.pack('>I', len(raw)) + kind + raw + struct.pack('>I', zlib.crc32(kind+raw))


def fixture():
    blank = root/'vide'
    images = root/'images'
    blank.mkdir(exist_ok=True)
    images.mkdir(exist_ok=True)
    for index in range(72):
        line = bytes((index*3 % 256, index*5 % 256, index*7 % 256)) * 768
        data = (b'\x00' + line) * 512
        (images/f'image-{index:02}.png').write_bytes(
            b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR', struct.pack('>IIBBBBB',768,512,8,2,0,0,0))
            + chunk(b'IDAT', zlib.compress(data)) + chunk(b'IEND', b''))
    return (('local-vide', blank), ('miniatures', images))


def test(run):
    started = time.monotonic()
    until = started + 180
    while not xorg():
        if time.monotonic() >= until:
            raise SystemExit('Session Cinnamon indisponible')
        time.sleep(2)
    writer.writerow([run, 'attente-bureau', '', '', '', '', round(time.monotonic()-started, 2)])
    sys.stdout.flush()
    session_env()
    idle = 5 if '--rapide' in sys.argv else 120
    time.sleep(idle)
    measure(f'repos-{idle}s', run)
    sys.stdout.flush()
    for stage, directory in fixture():
        measure(stage+'-avant', run)
        def windows():
            found = subprocess.run(['xdotool', 'search', '--onlyvisible', '--class', '[Nn]emo'],
                                   capture_output=True, text=True, timeout=5)
            return set(found.stdout.split())
        initial = windows()
        subprocess.Popen(['nemo', '--no-desktop', str(directory)],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(12)
        opened = windows() - initial
        if not opened:
            writer.writerow([run, stage+'-fenêtre-absente', '', '', '', '', ''])
        measure(stage+'-navigation', run)
        for window in opened:
            try:
                subprocess.run(['xdotool', 'windowclose', window], timeout=5,
                               capture_output=True, check=False)
            except subprocess.TimeoutExpired:
                continue
        time.sleep(4)
        if opened & windows():
            writer.writerow([run, stage+'-fermeture-non-confirmée', '', '', '', '', ''])
        measure(stage+'-après-fermeture', run)
    sys.stdout.flush()


writer = csv.writer(sys.stdout, delimiter='\t', lineterminator='\n')
writer.writerow(['essai', 'étape', 'processus', 'instances', 'pss_kio', 'cpu_%_un_coeur', 'attente_s'])
test(sys.argv[1])
