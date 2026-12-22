import 'package:supabase_flutter/supabase_flutter.dart';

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
