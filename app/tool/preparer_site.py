"""Prépare build/web avant la publication du site.

1. Range les fichiers de l'application dans un dossier au nom de la version
   (app-<version>/). La page d'accueil, toujours lue sur le réseau, désigne ce
   dossier : une copie gardée par le navigateur ne peut plus passer pour la
   nouvelle version. Le moteur (canvaskit, lourd) prend un nom tiré de son
   contenu : il n'est retéléchargé que s'il change.
2. Écrit precache.json : fichiers que sw.js garde pour le mode avion. Seulement
   ce qu'utilise un iPhone (Safari) : ni variantes pour Chrome, ni débogage.

3. Retire les polices de formules (20 fichiers) de celles que Flutter attend
   avant son premier écran ; l'application les charge ensuite elle-même
   (lib/ui/chargement_pages.dart). Annonce dès la page d'accueil les fichiers
   du premier écran, pour que le navigateur les demande sans attendre.

Usage : python3 tool/preparer_site.py build/web <version>
"""
import hashlib
import json
import os
import sys

root, version = sys.argv[1], sys.argv[2]


def path(name):
    return os.path.join(root, name)


def replace(name, old, new):
    with open(path(name), encoding='utf-8') as f:
        text = f.read()
    if text.count(old) != 1:
        sys.exit(f'{name} : « {old} » attendu une seule fois')
    with open(path(name), 'w', encoding='utf-8') as f:
        f.write(text.replace(old, new))


with open(path('assets/FontManifest.json'), encoding='utf-8') as f:
    fonts = json.load(f)
math_fonts = [f for f in fonts if f['family'].startswith('packages/flutter_math_fork/')]
if not math_fonts:
    sys.exit('Polices de formules introuvables dans FontManifest.json')
fonts = [f for f in fonts if f not in math_fonts]
for name, content in (('FontManifest', fonts), ('PolicesFormules', math_fonts)):
    with open(path(f'assets/{name}.json'), 'w', encoding='utf-8') as f:
        json.dump(content, f)

app = f'app-{version}'
with open(path('canvaskit/canvaskit.wasm'), 'rb') as f:
    engine = 'canvaskit-' + hashlib.sha256(f.read()).hexdigest()[:8]

replace('flutter_bootstrap.js', 'const siteConfig = {};', 'const siteConfig = ' + json.dumps({
    'entrypointBaseUrl': f'{app}/',
    'assetBase': f'{app}/',
    'canvasKitBaseUrl': f'{engine}/',
}) + ';')
replace('index.html', 'src="flutter_bootstrap.js"', f'src="{app}/flutter_bootstrap.js"')
first = ['FontManifest.json'] + [v['asset'] for f in fonts for v in f['fonts']]
replace('index.html', '</head>', ''.join(
    [f'  <link rel="preload" as="script" href="{app}/main.dart.js">\n'] +
    [f'  <link rel="preload" as="fetch" crossorigin href="{app}/assets/{n}">\n' for n in first]
) + '</head>')
replace('sw.js', "'moteur-v1'", f"'{engine}'")
replace('sw.js', "'plateforme-s2-v1'", f"'plateforme-s2-{version}'")

os.mkdir(path(app))
# Avec le code principal, ses morceaux chargés à la demande, s'il y en a.
parts = [n for n in os.listdir(root) if n.startswith('main.dart.js_') and n.endswith('.part.js')]
for name in ('main.dart.js', 'flutter_bootstrap.js', 'assets', *parts):
    os.rename(path(name), path(f'{app}/{name}'))
os.rename(path('canvaskit'), path(engine))

skip_prefixes = tuple(f'{engine}/{p}' for p in ('chromium/', 'webparagraph/', 'skwasm', 'wimp'))
skip_suffixes = ('.last_build_id', '.map', '.symbols', 'NOTICES', 'precache.json',
                 'flutter_service_worker.js', 'sw.js', '.nojekyll', 'index.html')

files = []
for d, _, names in os.walk(root):
    for n in names:
        rel = os.path.relpath(os.path.join(d, n), root).replace(os.sep, '/')
        if not rel.startswith(skip_prefixes) and not rel.endswith(skip_suffixes):
            files.append(rel)
files.sort()
with open(path('precache.json'), 'w') as f:
    json.dump(files, f, indent=0)
print(f'Version {version} : {len(files)} fichiers gardés pour le mode avion')
