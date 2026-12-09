#!/usr/bin/env python3
"""Met en forme la livraison 0.15 à partir des preuves présentes."""
import csv
import json
from pathlib import Path

root = Path('/2tb/anasoft/LesBin/0.15')
deliver = root/'livraison'
proof = root/'preuves'
candidate = deliver
for image_dir in (root/'candidate-minihud', root/'candidate-boot-info', root/'candidate-cache-zstd'):
    verified = image_dir/'preuves/verification-iso.log'
    if verified.is_file() and verified.read_text().strip() == 'lesbin-0.15-x86_64.iso: OK':
        candidate = image_dir
        break
iso = json.loads((candidate/'iso.json').read_text())


def text(relative):
    try:
        return (proof/relative).read_text(errors='replace')
    except FileNotFoundError:
        return ''


def statuses(guest):
    out = {}
    for table in ('validation','session-retest'):
        path = proof/f'vm-{guest}/{table}.tsv'
        if path.is_file():
            with path.open(newline='') as stream:
                for row in csv.DictReader(stream, delimiter='\t'):
                    out[row['test']] = (row['état'], f'preuves/{path.parent.name}/{row["preuve"]}')
    return out


def find(token, *files):
    return next((f'preuves/{part}' for part in files if token in text(part)), '')


uefi = statuses('uefi-install')
early = statuses('finale-uefi')
bios = statuses('finale-bios')
check = [['test','état','preuve']]
checks = {'Live BIOS et identité corrigée': bios.get('os-release', ('SKIP', '')),
          'Live UEFI et identité corrigée': uefi.get('os-release', early.get('os-release', ('SKIP','')))}
for name, data in [('BIOS',bios),('UEFI',uefi)]:
    for label, probe in [('runit','runit'),('Cinnamon','cinnamon'),('réseau','reseau'),('audio','audio'),
                         ('actions Polkit','policy'),('agents existants','agents')]:
        checks[f'{name} {label}'] = data.get(probe, ('SKIP',''))
for title, token, *parts in [
        ('SHA-256 ISO','lesbin-0.15-x86_64.iso: OK','verification-iso-finale.log'),
        ('Tests backend avec inventaire EFI','Ran 15 tests','reprise-backend-boot-info.log'),
        ('miniHud AppImage autonome','minihud OK','vm-reprise-uefi/minihud-test-appimage.log'),
        ('Chemins du configurateur miniHud dans Cinnamon','PASS lancement miniHud AppImage','tests-gtk-minihud.log'),
        ('Live UEFI dernière ISO','PASS démarrage live UEFI de candidate-minihud','vm-reprise-secours/candidate-live.log'),
        ('Régressions 0.14','shortcuts, kdeconnect, docker: OK','tests-regression.log'),
        ('Cinq modules et annulation GTK','PASS gaming GTK3/Cinnamon','tests-gtk.log'),
        ('Restauration fichiers ext4','PASS restauration de fichiers réelle ext4','vm-uefi-install/restauration.log','vm-candidate/restauration.log'),
        ('Restauration fichiers Btrfs','PASS restauration de fichiers réelle btrfs','vm-uefi-install/restauration.log','vm-candidate/restauration.log'),
        ('.deb Podman rootless Ubuntu','PASS .deb Ubuntu APT','vm-reprise-uefi/deb.log','vm-uefi-install/deb.log'),
        ('.deb conversion native après ajout de zstd','PASS .deb natif XBPS','vm-reprise-uefi/deb.log','vm-uefi-install/deb-native-zstd-valider.log','vm-uefi-install/deb-native.log','vm-uefi-install/deb.log'),
        ('Installation Calamares UEFI','PASS installation Calamares','vm-reprise-uefi/installation-résultat.txt','vm-uefi-sans-avx/installation-résultat.txt','vm-uefi-install/installation-résultat.txt'),
        ('Redémarrage UEFI du système installé','PASS redémarrage installé','vm-reprise-uefi/redémarrage-résultat.txt','vm-uefi-sans-avx/redémarrage-résultat.txt','vm-uefi-install/redémarrage-résultat.txt'),
        ('OpenGL physique sous 0.14','OpenGL renderer string: NVIDIA','gaming-materiel-hote.txt'),
        ('Profil léger et retour standard','Profil standard restauré','vm-base/retour-profil.log'),
]:
    location = find(token,*parts)
    if location:
        checks[title] = ('PASS', location)
    elif title == 'Installation Calamares UEFI' and 'segfault' in text('vm-uefi-install/calamares-qt-failure.log'):
        checks[title] = ('FAIL', 'preuves/vm-uefi-install/calamares-qt-failure.log')
    elif title == '.deb Podman rootless Ubuntu' and 'Permission denied' in text('vm-uefi-install/deb-cache-refuse.log'):
        checks[title] = ('FAIL', 'preuves/vm-uefi-install/deb-cache-refuse.log. Relance après réparation locale dans deb.log.')
    elif title.startswith('.deb conversion native') and 'BEGIN .deb natif XBPS' in text('vm-uefi-install/deb-native.log'):
        checks[title] = ('FAIL', 'preuves/vm-uefi-install/deb-native.log')
    else:
        checks[title] = ('SKIP', ', '.join(f'preuves/{part}' for part in parts))
corrected = root/'candidate-cache-zstd/preuves/verification-iso.log'
if corrected.is_file() and corrected.read_text().strip() == 'lesbin-0.15-x86_64.iso: OK':
    checks['SHA-256 ISO corrigée'] = ('PASS', str(corrected.relative_to(root)))
corrected_live = find('PASS démarrage UEFI de la candidate corrigée', 'vm-corrigee-uefi/candidate-corrigee.log')
checks['Live UEFI ISO corrigée et zstd'] = ('PASS', corrected_live) if corrected_live else ('SKIP', 'preuves/vm-corrigee-uefi/candidate-corrigee.log')
changes = 'vm-reprise-uefi/limine-kernel-actions.log'
for title, token in (
    ('Protection du noyau en UEFI installé', 'PASS protection réelle du noyau actif'),
    ('Sauvegarde et restauration Limine sur le FAT installé', 'PASS sauvegarde et restauration Limine'),
):
    location = find(token, changes)
    checks[title] = ('PASS', location) if location else ('SKIP', f'preuves/{changes}')
installed = statuses('reprise-uefi')
for label, probe in [('Cinnamon lance son gestionnaire de fenêtres', 'cinnamon'), ('PipeWire installé et sortie virtuelle', 'audio')]:
    checks[label] = installed.get(probe, ('SKIP', ''))
checks['Rendu graphique Cinnamon sur VGA QEMU standard'] = (
    ('FAIL', 'preuves/vm-reprise-uefi/console-cinnamon-redessin.png')
    if (proof/'vm-reprise-uefi/console-cinnamon-redessin.png').is_file() else ('SKIP', '')
)
checks['.deb natif sur la première image sans zstd'] = ('FAIL', 'preuves/vm-uefi-install/deb-native-zstd-absent.log')
checks['Installation Calamares BIOS'] = ('SKIP','Amorçage BIOS live validé. Installation BIOS non exécutée.')
checks['SMB en VM'] = ('SKIP','Aucun partage de test disponible.')
checks['Imprimante et USB matériel'] = ('SKIP','Périphériques physiques non attribués à la VM.')
checks['Changement réel de noyau avec NVIDIA DKMS'] = ('SKIP','Matrice sur matériel dédié manquante.')
checks['Steam et sessions de jeux représentatifs dans la candidate'] = ('SKIP','Aucun compte de jeu de test ni GPU physique attribué.')
checks['Rendu Cinnamon 2D en VM installée'] = (
    ('PASS', 'preuves/vm-reprise-uefi/console-cinnamon2d-deverrouillee.png')
    if (proof/'vm-reprise-uefi/bureau-2d-vérifié.txt').is_file() else ('SKIP', '')
)
restored = find('PASS demarrage du clone restaure et contenu verifie', 'vm-reprise-secours/redemarrage-restaure.log')
checks['Restauration intégrale suivie d’un redémarrage'] = (
    ('PASS', restored) if restored else ('SKIP', 'Restauration ext4/Btrfs validée sur volumes de test montés en VM.')
)
offline = find('PASS restauration hors ligne du système installé', 'vm-reprise-secours/restauration-système.log')
checks['Restauration hors ligne du système installé'] = (
    ('PASS', offline) if offline else ('SKIP', 'preuves/vm-reprise-secours/restauration-système.log')
)
checks['miniHud dans un jeu Vulkan'] = ('SKIP','AppImage 0.5 repérée sur le média de base. Surcouche en jeu non testée.')
checks['Reconstruction complète void-mklive depuis les dépôts'] = ('SKIP','ISO mklive 0.14 reconstruite à partir de son image de système vérifiée.')

with (deliver/'RAPPORT-TESTS.tsv').open('w',newline='') as stream:
    writer = csv.writer(stream,delimiter='\t',lineterminator='\n')
    writer.writerow(check[0])
    writer.writerows((title, status, evidence or 'Aucun résultat probant.') for title,(status,evidence) in checks.items())

with (deliver/'RAPPORT-LIVRAISON.txt').open('w') as stream:
    print('LesBin 0.15 — Candidate locale', file=stream)
    print(f'Chemin {candidate/iso["fichier"]}', file=stream)
    for name,value in iso.items():
        print(f'{name} {value}', file=stream)
    print(f'Paquets enregistrés : {len((candidate/"manifeste-paquets.tsv").read_text().splitlines())-1}.', file=stream)
    print('La source du build appartient à la branche locale lesbin-0.15.', file=stream)
    print('Le profil léger reste optionnel. Les valeurs mesurées concernent la VM TCG.', file=stream)
    print('Consulter RAPPORT-TESTS.tsv et la checklist versionnée pour les essais manquants.', file=stream)
    print('Les widgets Conky hérités peuvent encore afficher leur ancien libellé. Le titre Calamares et os-release ont été actualisés.', file=stream)
    print('Les essais utilisent des disques virtuels. L’ISO 0.14 et la machine hôte sont conservées.', file=stream)
