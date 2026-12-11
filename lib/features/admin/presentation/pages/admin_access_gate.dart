import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import 'simple_admin_dashboard_page.dart';

class AdminAccessGate extends StatelessWidget {
  const AdminAccessGate({super.key});

  @override
  Widget build(BuildContext context) {
    if (Firebase.apps.isEmpty) {
      return const _AdminMessage(
        title: 'Configuration Firebase requise',
        message: 'Configurez le projet locationandalous avec FlutterFire avant d’ouvrir l’espace administrateur.',
      );
    }

    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AdminLoading();
        }
        final user = snapshot.data;
        if (user == null) return const _AdminSignInPage();

        return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          future: FirebaseFirestore.instance.collection('admins').doc(user.uid).get(),
          builder: (context, adminSnapshot) {
            if (adminSnapshot.connectionState == ConnectionState.waiting) {
              return const _AdminLoading();
            }
            if (adminSnapshot.hasError) {
              return _AdminMessage(
                title: 'Erreur de vérification administrateur',
                message: 'Firestore ne permet pas de vérifier votre compte.\n\n'
                    'UID connecté : ${user.uid}\n'
                    'Projet Firebase : ${Firebase.app().options.projectId}\n\n'
                    'Détail technique : ${adminSnapshot.error}',
                actionLabel: 'Se déconnecter',
                onAction: () => FirebaseAuth.instance.signOut(),
              );
            }
            final data = adminSnapshot.data?.data();
            if (data == null || data['enabled'] != true) {
              return _AdminMessage(
                title: 'Accès non autorisé',
                message: data == null
                    ? 'Aucun document admins/${user.uid} n’a été trouvé dans le projet ${Firebase.app().options.projectId}.'
                    : 'Le document administrateur existe, mais le champ enabled doit être le booléen true.',
                actionLabel: 'Se déconnecter',
                onAction: () => FirebaseAuth.instance.signOut(),
              );
            }
            return const SimpleAdminDashboardPage();
          },
        );
      },
    );
  }
}

class _AdminSignInPage extends StatefulWidget {
  const _AdminSignInPage();

  @override
  State<_AdminSignInPage> createState() => _AdminSignInPageState();
}

class _AdminSignInPageState extends State<_AdminSignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Saisissez votre adresse e-mail et votre mot de passe.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on FirebaseAuthException catch (e) {
      setState(() => _error = switch (e.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Identifiants incorrects.',
        'too-many-requests' => 'Trop de tentatives. Réessayez plus tard.',
        'network-request-failed' => 'Connexion internet indisponible.',
        _ => 'Connexion impossible. Vérifiez votre compte.',
      });
    } catch (_) {
      setState(() => _error = 'Une erreur est survenue pendant la connexion.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.canvas,
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.hairline),
              boxShadow: const [BoxShadow(color: Color(0x0D0F2B24), blurRadius: 30, offset: Offset(0, 12))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 54, height: 54,
                  decoration: BoxDecoration(color: AppColors.forestDeep, borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.directions_car_filled_rounded, color: AppColors.goldLight, size: 27),
                ),
                const SizedBox(height: 24),
                const Text('ESPACE PROFESSIONNEL', style: TextStyle(color: AppColors.brassDeep, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.w900)),
                const SizedBox(height: 9),
                const Text('Administration', style: TextStyle(color: AppColors.forestDeep, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -.8)),
                const SizedBox(height: 8),
                const Text('Connectez-vous avec le compte administrateur de votre agence.', style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6)),
                const SizedBox(height: 24),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(Icons.mail_outline)),
                ),
                const SizedBox(height: 13),
                TextField(
                  controller: _password,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _signIn(),
                  decoration: InputDecoration(
                    labelText: 'Mot de passe',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 13),
                  Text(_error!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _signIn,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: _busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Se connecter'),
                  ),
                ),
                const SizedBox(height: 18),
                const Text('Accès réservé au personnel autorisé de STE : AUTO LOCATION ANDALOUSS.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 10, height: 1.5)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _AdminLoading extends StatelessWidget {
  const _AdminLoading();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: AppColors.canvas,
    body: Center(child: CircularProgressIndicator(color: AppColors.green)),
  );
}

class _AdminMessage extends StatelessWidget {
  const _AdminMessage({required this.title, required this.message, this.actionLabel, this.onAction});
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.canvas,
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.admin_panel_settings_outlined, color: AppColors.green, size: 48),
              const SizedBox(height: 16),
              Text(title, style: const TextStyle(color: AppColors.ink, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 9),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6)),
              if (actionLabel != null) ...[
                const SizedBox(height: 20),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
