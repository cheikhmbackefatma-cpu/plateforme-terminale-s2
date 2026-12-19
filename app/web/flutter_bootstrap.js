{{flutter_js}}
{{flutter_build_config}}

// Pas de service worker Flutter (obsolète) : le nôtre, sw.js, est enregistré
// dans index.html pour ouvrir la plateforme sans internet (mode avion).
_flutter.loader.load();
