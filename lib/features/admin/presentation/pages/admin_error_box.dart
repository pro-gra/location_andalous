import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

/// Turns a technical Firebase error into a sentence the agency can act on.
String explainAdminError(Object? error) {
  if (error is FirebaseFunctionsException) {
    switch (error.code) {
      case 'unauthenticated':
        return 'Votre session a expiré. Déconnectez-vous puis reconnectez-vous.';
      case 'permission-denied':
        return 'Ce compte n’est pas reconnu comme administrateur. Dans Firestore, le document admins/<votre UID> doit exister avec enabled = true.';
      case 'not-found':
        return 'Une fonction du serveur est introuvable : le serveur n’est pas à jour. Déployez-le avec : firebase deploy --only functions';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'Le serveur est injoignable. Vérifiez la connexion internet puis réessayez.';
      case 'failed-precondition':
        return error.message ?? 'Action impossible dans l’état actuel.';
      case 'invalid-argument':
        return error.message ?? 'Une valeur saisie est invalide.';
      default:
        return error.message ?? 'Erreur du serveur (${error.code}).';
    }
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'unauthorized':
        return 'Firebase refuse l’envoi : le compte n’est pas administrateur pour Storage. Déployez les règles (firebase deploy --only storage,firestore:rules) et vérifiez le document admins/<votre UID>.';
      case 'permission-denied':
        return 'Firebase refuse l’enregistrement : vérifiez que les règles Firestore sont déployées et que votre compte est administrateur.';
      case 'object-not-found':
        return 'Le fichier est introuvable dans Firebase Storage.';
      case 'canceled':
        return 'Envoi annulé.';
      case 'unauthenticated':
        return 'Votre session a expiré. Reconnectez-vous.';
      case 'retry-limit-exceeded':
      case 'unavailable':
        return 'Connexion interrompue. Vérifiez internet puis réessayez.';
      default:
        return '${error.message ?? 'Erreur Firebase'} (${error.code})';
    }
  }
  return '$error';
}

/// A clear "something failed" panel with the real reason and a retry button.
class AdminErrorBox extends StatelessWidget {
  const AdminErrorBox({
    super.key,
    required this.error,
    required this.onRetry,
    this.title = 'Chargement impossible',
  });

  final Object? error;
  final VoidCallback onRetry;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF0C9C2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFF9F3028)),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(color: Color(0xFF9F3028), fontSize: 15, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 10),
          Text(explainAdminError(error), style: const TextStyle(color: AppColors.ink, fontSize: 13, height: 1.55)),
          const SizedBox(height: 8),
          SelectableText(
            '$error',
            maxLines: 3,
            style: const TextStyle(color: AppColors.muted, fontSize: 10, height: 1.4),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}
