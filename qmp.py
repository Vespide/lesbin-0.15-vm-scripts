#!/usr/bin/env python3
"""Commandes QMP pour les seules VM de test LesBin."""
import argparse
import json
import re
import socket
import string
import sys
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('vm')
parser.add_argument('commande')
parser.add_argument('paramètres', nargs='?', default='{}')
args = parser.parse_args()
if not re.fullmatch(r'[A-Za-z0-9_-]+', args.vm):
    parser.error('Identifiant de VM invalide')
root = Path('/2tb/anasoft/LesBin/0.15/preuves')/('vm-'+args.vm)
with socket.socket(socket.AF_UNIX) as sock:
    sock.settimeout(30)
    sock.connect(str(root/'qmp'))
    with sock.makefile('rwb') as stream:
        greeting = json.loads(stream.readline())
        assert 'QMP' in greeting

        def execute(command, values):
            stream.write((json.dumps({'execute': command, 'arguments': values})+'\n').encode())
            stream.flush()
            while True:
                answer = json.loads(stream.readline())
                if 'return' in answer:
                    return answer['return']
                if 'error' in answer:
                    raise RuntimeError(answer['error'])

        execute('qmp_capabilities', {})
        if args.commande == 'capture':
            output = root/(args.paramètres if args.paramètres != '{}' else 'écran.ppm')
            if output.parent != root or output.suffix != '.ppm':
                parser.error('Nom de capture .ppm invalide.')
            execute('screendump', {'filename': str(output)})
            print(output)
        elif args.commande == 'saisir':
            value = sys.stdin.read()
            aliases = {' ': 'spc', '\n': 'ret', '-': 'minus', '/': 'slash', '.': 'dot'}
            allowed = string.ascii_letters + string.digits + ''.join(aliases)
            if len(value) > 160 or any(key not in allowed for key in value):
                parser.error('Caractères hors du clavier de test.')

            def key_event(code, down):
                return {'type': 'key', 'data': {'down': down,
                       'key': {'type': 'qcode', 'data': code}}}

            for key in value:
                code = aliases.get(key, key.lower())
                events = [key_event(code, True), key_event(code, False)]
                if key.isupper():
                    events = [key_event('shift', True), *events, key_event('shift', False)]
                execute('input-send-event', {'events': events})
        else:
            print(json.dumps(execute(args.commande, json.loads(args.paramètres))))
