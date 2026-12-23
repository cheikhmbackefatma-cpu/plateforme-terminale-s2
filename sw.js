// Service worker de la plateforme : garde une copie des fichiers du site sur
// l'appareil. Ouvertures suivantes rapides (rien à retélécharger) et ouverture
// possible en mode avion (épreuve sur iPhone, version web).
// Seuls les fichiers du site sont gardés : jamais les échanges avec Supabase.
// Le nom du cache change à chaque fabrication (GitHub Actions) : la nouvelle
// version est alors téléchargée en arrière-plan, puis utilisée à l'ouverture suivante.
const CACHE = 'plateforme-s2-134de17';

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    try {
      const res = await fetch('precache.json', { cache: 'no-store' });
      const files = await res.json();
      // « no-cache » : le navigateur vérifie chaque fichier auprès du serveur ;
      // un fichier déjà reçu et inchangé ne se retélécharge pas.
      await cache.addAll(['./', ...files].map((f) => new Request(f, { cache: 'no-cache' })));
    } catch (_) {
      await cache.add(new Request('./', { cache: 'no-cache' })).catch(() => {});
    }
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key !== CACHE) await caches.delete(key);
    }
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
    // Page d'accueil : réseau d'abord (petite), copie locale sans internet.
    if (req.mode === 'navigate') {
      try {
        const res = await fetch(req);
        if (res.ok) cache.put('./', res.clone());
        return res;
      } catch (err) {
        return (await cache.match('./')) || Response.error();
      }
    }
    // Autres fichiers (gros) : copie locale d'abord, réseau seulement si absente.
    const hit = await cache.match(req, { ignoreSearch: true });
    if (hit) return hit;
    const res = await fetch(req);
    if (res.ok) cache.put(req, res.clone());
    return res;
  })());
});
