{{flutter_js}}
{{flutter_build_config}}

// Pas de service worker Flutter (obsolète) : le nôtre, sw.js, est enregistré
// une fois l'application affichée (voir plus bas), pour ne pas ralentir la
// première ouverture sur une connexion lente.
// Dossiers de la version publiée, remplis par tool/preparer_site.py.
const siteConfig = {};

_flutter.loader.load({
  config: siteConfig,
  onEntrypointLoaded: async (engineInitializer) => {
    const status = document.getElementById('chargement-texte');
    if (status) status.textContent = 'Démarrage…';
    const appRunner = await engineInitializer.initializeEngine(siteConfig);
    // L'écran de chargement reste jusqu'à la première image de l'application :
    // sans cela, la page est blanche pendant que l'application se prépare.
    const affichee = new Promise((ok) => {
      window.addEventListener('flutter-first-frame', ok, { once: true });
    });
    await appRunner.runApp();
    await affichee;
    const splash = document.getElementById('chargement');
    if (splash) splash.remove();
    // Copie du site pour le mode avion : téléchargée après l'affichage,
    // en reprenant surtout les fichiers déjà reçus (cache du navigateur).
    if ('serviceWorker' in navigator) {
      setTimeout(() => navigator.serviceWorker.register('sw.js').catch(() => {}), 3000);
    }
  },
});
