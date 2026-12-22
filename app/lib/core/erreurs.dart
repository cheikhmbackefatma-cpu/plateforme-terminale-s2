import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

/// Traduit les erreurs techniques en messages compréhensibles par un élève.
String messageErreur(Object error) {
  if (error is AuthException) {
    final m = error.message.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return 'Identifiant ou mot de passe incorrect.';
    }
    if (m.contains('already registered') || m.contains('already exists')) {
      return 'Un compte existe déjà avec cet identifiant.';
    }
    if (m.contains('password')) {
      return 'Mot de passe refusé : utilisez au moins 8 caractères.';
    }
    if (m.contains('rate limit')) {
      return 'Trop de tentatives. Réessayez dans quelques minutes.';
    }
    return error.message;
  }
  if (error is PostgrestException) {
    if (error.code == 'P0002') return 'Code d\'invitation invalide ou fermé.';
    if (error.code == '42501') return 'Action non autorisée.';
    if (error.code == 'PGRST202') {
      return 'Cette action demande une mise à jour de la base de données.';
    }
    return error.message;
  }
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map && details['error'] is String) {
      return details['error'] as String;
    }
    return 'Erreur du serveur (${error.status}).';
  }
  final text = error.toString();
  if (text.contains('SocketException') || text.contains('ClientException')) {
    return 'Pas de connexion internet. Réessayez quand le réseau revient.';
  }
  return 'Une erreur est survenue : $text';
}

/// Raison lisible d'un échec d'envoi de notification (fonction notify-class).
String notifyErrorMessage(Object error) {
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map && details['error'] is String) {
      return details['error'] as String;
    }
    switch (error.status) {
      case 404:
        return 'la fonction notify-class n\'est pas en ligne dans Supabase.';
      case 401:
        return 'Supabase a refusé l\'appel (401). Dans Supabase, ouvrez la '
            'fonction notify-class et désactivez « Verify JWT ».';
      case 501:
        return 'le secret FIREBASE_SERVICE_ACCOUNT manque dans Supabase.';
    }
    final text = details is Map
        ? (details['message'] ?? details['msg'] ?? details).toString()
        : '${details ?? ''}';
    return 'erreur ${error.status} du serveur. $text'.trim();
  }
  // Sur le site, une fonction absente ou refusée ressemble à une coupure réseau.
  return 'appel de la fonction notify-class impossible (fonction absente, '
      'refusée ou pas de réseau) : $error';
}

/// La clé FIREBASE_SERVICE_ACCOUNT de Supabase doit venir du même projet
/// Firebase que l'application : sinon Firebase accepte l'envoi, mais aucun
/// téléphone ne le reçoit. Renvoie la raison à afficher, ou null si tout va bien.
String? wrongFirebaseProject(Object? response) {
  final sent = response is Map ? response['project_id'] : null;
  const expected = AppConfig.firebaseProjectId;
  if (sent is! String || expected.isEmpty || sent == expected) return null;
  return 'la clé FIREBASE_SERVICE_ACCOUNT de Supabase vient du projet Firebase '
      '« $sent » au lieu de « $expected » : les téléphones ne reçoivent rien. '
      'Recréez la clé dans le projet « $expected ».';
}
