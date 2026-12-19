"""Écrit build/web/precache.json : fichiers que sw.js garde pour le mode avion.

On ne garde que ce qu'utilise un iPhone (Safari) : pas les variantes pour
Chrome, ni les fichiers de débogage. Usage : python3 tool/precache.py build/web
"""
import json
import os
import sys

root = sys.argv[1]
skip_dirs = ('canvaskit/chromium/', 'canvaskit/webparagraph/')
skip_prefixes = ('canvaskit/skwasm', 'canvaskit/wimp')
skip_suffixes = ('.last_build_id', '.map', '.symbols', 'NOTICES', 'precache.json',
                 'flutter_service_worker.js', 'sw.js', '.nojekyll')

files = []
for d, _, names in os.walk(root):
    for n in names:
        rel = os.path.relpath(os.path.join(d, n), root).replace(os.sep, '/')
        if rel.startswith(skip_dirs) or rel.startswith(skip_prefixes):
            continue
        if rel.endswith(skip_suffixes):
            continue
        files.append(rel)
files.sort()
with open(os.path.join(root, 'precache.json'), 'w') as f:
    json.dump(files, f, indent=0)
print(f'{len(files)} fichiers gardés pour le mode avion')
