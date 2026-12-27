import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Charge les pages des espaces élève et prof (lib/ui/pages.dart).
///
/// Sur le site, elles arrivent après la page de connexion, qui s'affiche ainsi
/// plus tôt ; elles se chargent sans attendre d'être demandées, pour être déjà
/// là à la connexion. Dans l'application installée, tout est déjà présent.
class ChargementPages extends ChangeNotifier {
  ChargementPages(this._load);

  final Future<void> Function() _load;

  bool ready = false;
  bool failed = false;
  bool _loading = false;

  /// Sans effet si les pages sont là ou en route ; réessaie après un échec.
  Future<void> load() async {
    if (ready || _loading) return;
    _loading = true;
    if (failed) {
      failed = false;
      notifyListeners();
    }
    try {
      await _load();
      ready = true;
    } catch (e) {
      failed = true;
      debugPrint('Pages non chargées : $e');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}

/// Polices des formules (20 fichiers), retirées du démarrage du site par
/// tool/preparer_site.py. Une formule déjà affichée se redessine à l'arrivée
/// de sa police. Sans la liste (application installée, essais), rien à faire :
/// Flutter les a déjà chargées.
Future<void> chargerPolicesFormules() async {
  if (!kIsWeb) return;
  final List<dynamic> families;
  try {
    families = jsonDecode(
      await rootBundle.loadString('PolicesFormules.json'),
    ) as List<dynamic>;
  } catch (_) {
    return;
  }
  await Future.wait([
    for (final f in families.cast<Map<String, dynamic>>()) _police(f),
  ]);
}

Future<void> _police(Map<String, dynamic> family) async {
  // Connexion coupée : plusieurs essais, sinon les formules resteraient mal
  // dessinées jusqu'à la prochaine ouverture.
  for (var essai = 0; ; essai++) {
    try {
      final files = await Future.wait([
        for (final f in family['fonts'] as List<dynamic>)
          rootBundle.load((f as Map<String, dynamic>)['asset'] as String),
      ]);
      final loader = FontLoader(family['family'] as String);
      for (final f in files) {
        loader.addFont(Future.value(f));
      }
      return await loader.load();
    } catch (e) {
      if (essai == 4) {
        debugPrint('Police non chargée : $e');
        return;
      }
      await Future<void>.delayed(Duration(seconds: 2 << essai));
    }
  }
}
