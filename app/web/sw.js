// Service worker de la plateforme : garde une copie des fichiers du site pour
// qu'il s'ouvre même en mode avion (épreuve sur iPhone, version web).
// Réseau d'abord (mises à jour immédiates), copie locale si pas d'internet.
// Seuls les fichiers du site sont gardés : jamais les échanges avec Supabase.
const CACHE = 'plateforme-s2-v1';

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    try {
      // Liste produite à la fabrication du site (GitHub Actions).
      const res = await fetch('precache.json', { cache: 'no-store' });
      const files = await res.json();
      await cache.addAll(['./', ...files]);
    } catch (_) {
      await cache.add('./').catch(() => {});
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
    try {
      const res = await fetch(req);
      if (res.ok) cache.put(req, res.clone());
      return res;
    } catch (err) {
      const hit = await cache.match(req, { ignoreSearch: true });
      if (hit) return hit;
      if (req.mode === 'navigate') {
        const home = await cache.match('./');
        if (home) return home;
      }
      throw err;
    }
  })());
});
