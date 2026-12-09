#!/usr/bin/env python3
"""Synthèse des essais VM sans extrapolation au poste physique."""
import csv
import statistics
from pathlib import Path

root = Path('/2tb/anasoft/LesBin/0.15/preuves/vm-base')
results = {}
for group in ('standard', 'leger'):
    trials = list(root.glob(group+'-*.tsv'))
    rows = []
    for trial in sorted(trials):
        with trial.open(newline='') as stream:
            rows.extend(csv.DictReader(stream, delimiter='\t'))
    results[group] = rows

print('Essais VM UEFI | QEMU TCG, 6 vCPU, 8 Gio, LesBin 0.14 ; changements dans le compte test.')
print('L’attente bureau est mesurée après la commande de redémarrage de LightDM, puis repos de 120 s.')
print('Résultats au repos, PSS en Kio, CPU en pourcentage d’un cœur virtuel (fenêtre de 2 s).')
print('Profil\tEssais complets\tCinnamon PSS\tNemo PSS\tnemo-desktop PSS\tConky PSS\tCPU Cinnamon\tCPU Conky\tAttente observée (s)')
for group, rows in results.items():
    idle = [row for row in rows if row['étape'] == 'repos-120s']
    completed = {row['essai'] for row in idle}
    if not completed:
        print(group, '0', 'mesures non achevées', sep='\t')
        continue
    def samples(name, metric):
        values = [float(row[metric]) for row in idle if row['processus'] == name]
        return f'{statistics.median(values):.1f}' if values else 'SKIP'
    report = [group, len(completed)]
    report.extend(samples(name,'pss_kio') for name in ('cinnamon','nemo','nemo-desktop','conky'))
    report.extend(samples(name,'cpu_%_un_coeur') for name in ('cinnamon','conky'))
    report.append(', '.join(row['attente_s'] for row in rows if row['étape']=='attente-bureau'))
    print(*report, sep='\t')
print()
print('Les fichiers TSV bruts fournissent les relevés de navigation. Un résultat marqué')
print('fenêtre-absente ne prouve ni le rendu des miniatures ni une fermeture observable.')
print('Les GPU physiques, les jeux, SMB et l’impression demandent des essais séparés.')
