import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

class CustomerReviewsSection extends StatelessWidget {
  const CustomerReviewsSection({super.key});

  Future<List<Map<String, dynamic>>> _load() async {
    final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('listPublicReviews').call();
    final rows = (result.data as Map)['reviews'] as List? ?? const [];
    return rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _openReviewForm(BuildContext context) async {
    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _ReviewSubmissionDialog(),
    );
    if (submitted == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Merci ! Votre avis a été envoyé et attend la validation de l’agence.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _load(),
    builder: (context, snapshot) {
      final reviews = snapshot.data ?? const <Map<String, dynamic>>[];
      return Container(
        width: double.infinity,
        color: const Color(0xFFF7F5EF),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 54),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('AVIS DE NOS CLIENTS', style: TextStyle(
                color: Color(0xFFB58A4A), fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.w900,
              )),
              const SizedBox(height: 10),
              const Text('Ils ont voyagé avec nous.', style: TextStyle(
                color: Color(0xFF173C35), fontSize: 30, fontWeight: FontWeight.w900,
              )),
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => _openReviewForm(context),
                    icon: const Icon(Icons.rate_review_outlined),
                    label: const Text('Donner mon avis'),
                  ),
                  const Text(
                    'Réservé aux clients ayant terminé une location.',
                    style: TextStyle(color: Color(0xFF718078), fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (snapshot.connectionState == ConnectionState.waiting && reviews.isEmpty)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.hasError)
                const Text(
                  'Impossible de charger les avis pour le moment. Vous pouvez tout de même déposer votre avis.',
                  style: TextStyle(color: Color(0xFF718078)),
                )
              else if (reviews.isEmpty)
                const Text(
                  'Aucun avis publié pour le moment. Soyez le premier à partager votre expérience.',
                  style: TextStyle(color: Color(0xFF718078)),
                )
              else
                Wrap(spacing: 14, runSpacing: 14, children: [
                  for (final review in reviews)
                    SizedBox(
                      width: 340,
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE7E2D8)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(
                            List.filled((review['rating'] as num?)?.toInt() ?? 0, '★').join(),
                            style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 19, letterSpacing: 2),
                          ),
                          const SizedBox(height: 10),
                          Text('${review['comment'] ?? ''}', style: const TextStyle(
                            color: Color(0xFF35443D), height: 1.6, fontSize: 13,
                          )),
                          const SizedBox(height: 14),
                          Text('${review['customerName'] ?? 'Client vérifié'}', style: const TextStyle(
                            color: Color(0xFF173C35), fontWeight: FontWeight.w900,
                          )),
                          Text('${review['modelName'] ?? 'Location'}', style: const TextStyle(
                            color: Color(0xFF718078), fontSize: 11,
                          )),
                        ]),
                      ),
                    ),
                ]),
            ]),
          ),
        ),
      );
    },
  );
}

class _ReviewSubmissionDialog extends StatefulWidget {
  const _ReviewSubmissionDialog();

  @override
  State<_ReviewSubmissionDialog> createState() => _ReviewSubmissionDialogState();
}

class _ReviewSubmissionDialogState extends State<_ReviewSubmissionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _phone = TextEditingController();
  final _comment = TextEditingController();
  int _rating = 5;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _phone.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _sending = true; _error = null; });
    try {
      final code = _code.text.trim().toUpperCase().replaceAll(' ', '');
      final phone = _phone.text.trim().replaceAll(RegExp(r'[\\s().-]'), '');
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('submitCustomerReview')
          .call({
            'trackingCode': code,
            'phone': phone,
            'rating': _rating,
            'comment': _comment.text.trim(),
          });
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message ?? switch (e.code) {
          'not-found' => 'Code de suivi ou téléphone incorrect.',
          'failed-precondition' => 'Vous pourrez noter votre expérience après la fin de la location.',
          'already-exists' => 'Un avis a déjà été envoyé pour cette réservation.',
          'unauthenticated' => 'Vérification impossible. Réessayez.',
          _ => 'Erreur ${e.code}. Réessayez dans un instant.',
        };
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible d’envoyer votre avis. Vérifiez votre connexion.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Partagez votre expérience'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'Pour vérifier votre location, indiquez le code de suivi et le téléphone utilisés lors de la réservation. La location doit être terminée.',
              style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF718078)),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Code de suivi', hintText: 'AND-XXXXXXXX'),
              validator: (value) => (value ?? '').trim().isEmpty ? 'Saisissez votre code de suivi.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Téléphone de réservation', hintText: '+212 6XX XXX XXX'),
              validator: (value) => (value ?? '').trim().isEmpty ? 'Saisissez votre téléphone.' : null,
            ),
            const SizedBox(height: 16),
            const Text('Votre note', style: TextStyle(fontWeight: FontWeight.w700)),
            Row(children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: _sending ? null : () => setState(() => _rating = i),
                  icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: const Color(0xFFB58A4A), size: 30),
                ),
            ]),
            TextFormField(
              controller: _comment,
              maxLines: 4,
              maxLength: 800,
              decoration: const InputDecoration(labelText: 'Votre commentaire', hintText: 'Racontez votre expérience…'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12)),
            ],
          ]),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _sending ? null : () => Navigator.of(context).pop(false),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: _sending ? null : _submit,
        child: _sending
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Text('Envoyer mon avis'),
      ),
    ],
  );
}
