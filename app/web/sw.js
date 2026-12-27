// Service worker de la plateforme : garde une copie des fichiers du site sur
// l'appareil. Ouvertures suivantes rapides (rien à retélécharger) et ouverture
// possible en mode avion (épreuve sur iPhone, version web).
// Seuls les fichiers du site sont gardés : jamais les échanges avec Supabase.
// La page d'accueil vient toujours du réseau quand il y en a : elle désigne le
// dossier de la dernière version (voir tool/preparer_site.py), utilisée aussitôt.
// Le nom du cache change à chaque fabrication : la copie complète pour le mode
// avion se refait alors en arrière-plan. En attendant, l'ancienne copie sert.
const CACHE = 'plateforme-s2-v1';

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    const res = await fetch('precache.json', { cache: 'no-store' });
    const files = await res.json();
    // « no-cache » : le navigateur vérifie chaque fichier auprès du serveur ;
    // un fichier déjà reçu et inchangé ne se retélécharge pas. Si un seul manque
    // (connexion coupée), l'installation échoue, l'ancienne copie complète reste
    // en service et le navigateur réessaie à la prochaine ouverture.
    await cache.addAll(['./', ...files].map((f) => new Request(f, { cache: 'no-cache' })));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    // La version précédente est gardée : un onglet resté ouvert peut encore en
    // avoir besoin (ses fichiers ne sont plus sur le serveur).
    const others = (await caches.keys()).filter((key) => key !== CACHE);
    for (const key of others.slice(0, -1)) await caches.delete(key);
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    // Page d'accueil : réseau d'abord (petite), copie locale sans internet. La
    // copie n'est pas remplacée ici : elle doit aller avec les fichiers gardés.
    if (req.mode === 'navigate') {
      try {
        return await fetch(req.url, { cache: 'no-cache' });
      } catch (err) {
        return (await cache.match('./')) || Response.error();
      }
    }
    // Autres fichiers (gros) : copie locale d'abord, réseau seulement si absente.
    const hit = (await cache.match(req, { ignoreSearch: true })) ||
        (await caches.match(req, { ignoreSearch: true }));
    if (hit) return hit;
    const res = await fetch(req);
    if (res.ok) cache.put(req, res.clone());
    return res;
  })());
});
