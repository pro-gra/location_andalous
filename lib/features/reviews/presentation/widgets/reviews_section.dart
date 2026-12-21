import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/responsive_grid.dart';
import '../../../home/presentation/widgets/price_simulator.dart' show Translate;

class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.rating, this.size = 17});
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i ? Icons.star_rounded : (rating >= i - .5 ? Icons.star_half_rounded : Icons.star_outline_rounded),
            size: size,
            color: AppColors.brass,
          ),
      ]);
}

/// Approved customer reviews + the "leave a review" dialog. Only customers with
/// a completed rental can review (checked on the server with tracking code + phone).
class ReviewsSection extends StatelessWidget {
  const ReviewsSection({super.key, required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('reviews').where('status', isEqualTo: 'approved').snapshots(),
      builder: (context, snapshot) {
        final docs = [...(snapshot.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])];
        docs.sort((a, b) {
          final x = a.data()['createdAt'];
          final y = b.data()['createdAt'];
          if (x is Timestamp && y is Timestamp) return y.compareTo(x);
          return 0;
        });
        final ratings = [for (final d in docs) (d.data()['rating'] as num?)?.toDouble() ?? 0];
        final average = ratings.isEmpty ? 0.0 : ratings.reduce((a, b) => a + b) / ratings.length;

        final header = Wrap(
          spacing: 24,
          runSpacing: 14,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (docs.isNotEmpty)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text(average.toStringAsFixed(1), style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: AppColors.forestDeep, height: 1)),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  StarRow(rating: average, size: 20),
                  const SizedBox(height: 3),
                  Text(t('${docs.length} avis clients', '${docs.length} customer reviews', '${docs.length} تقييمات'), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ]),
            OutlinedButton.icon(
              onPressed: () => showDialog<void>(context: context, builder: (_) => _ReviewDialog(t: t)),
              icon: const Icon(Icons.rate_review_outlined, size: 18),
              label: Text(t('Laisser un avis', 'Write a review', 'اترك تقييماً')),
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.forestDeep, side: const BorderSide(color: AppColors.brass), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14), shape: const StadiumBorder()),
            ),
          ],
        );

        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          header,
          if (docs.isNotEmpty) ...[
            const SizedBox(height: 26),
            ResponsiveGrid(
              minTileWidth: 300,
              equalHeight: true,
              children: [
                for (final d in docs.take(9))
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE8E3DA))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      StarRow(rating: (d.data()['rating'] as num?)?.toDouble() ?? 0),
                      const SizedBox(height: 10),
                      if ((d.data()['comment'] as String? ?? '').trim().isNotEmpty)
                        Text('“${d.data()['comment']}”', style: const TextStyle(color: AppColors.ink, fontSize: 14, height: 1.6)),
                      const SizedBox(height: 14),
                      Text(d.data()['name'] as String? ?? '', style: const TextStyle(color: AppColors.forestDeep, fontWeight: FontWeight.w800, fontSize: 13)),
                      if ((d.data()['modelName'] as String? ?? '').isNotEmpty)
                        Text(d.data()['modelName'] as String, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                    ]),
                  ),
              ],
            ),
          ],
        ]);
      },
    );
  }
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({required this.t});
  final Translate t;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _code = TextEditingController();
  final _phone = TextEditingController();
  final _comment = TextEditingController();
  int _rating = 5;
  bool _sending = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _phone.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = widget.t;
    if (_code.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      setState(() => _error = t('Indiquez votre code de suivi et votre téléphone.', 'Enter your tracking code and phone number.', 'أدخل رمز التتبع ورقم الهاتف.'));
      return;
    }
    setState(() { _sending = true; _error = null; });
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('submitReview').call({
        'trackingCode': _code.text.trim(),
        'phone': _phone.text.trim(),
        'rating': _rating,
        'comment': _comment.text.trim(),
      });
      if (mounted) setState(() { _sending = false; _done = true; });
    } on FirebaseFunctionsException catch (e) {
      if (mounted) setState(() { _sending = false; _error = e.message ?? t('Envoi impossible.', 'Could not send.', 'تعذر الإرسال.'); });
    } catch (_) {
      if (mounted) setState(() { _sending = false; _error = t('Envoi impossible. Réessayez.', 'Could not send. Try again.', 'تعذر الإرسال. أعد المحاولة.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      backgroundColor: Colors.white,
      title: Text(_done ? t('Merci !', 'Thank you!', 'شكراً لك!') : t('Votre avis', 'Your review', 'تقييمك')),
      content: SizedBox(
        width: 420,
        child: _done
            ? Text(t('Votre avis a bien été reçu. Il sera publié après validation par notre équipe.', 'Your review was received. It will be published once our team approves it.', 'تم استلام تقييمك وسيُنشر بعد موافقة فريقنا.'))
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('Réservé aux clients ayant terminé une location. Utilisez le code de suivi reçu lors de votre réservation.', 'For customers who completed a rental. Use the tracking code you received when booking.', 'للعملاء الذين أنهوا إيجاراً. استخدم رمز التتبع الذي استلمته عند الحجز.'), style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5)),
                  const SizedBox(height: 14),
                  TextField(controller: _code, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: t('Code de suivi (AND-32-CARACTÈRES-HEX)', 'Tracking code (AND-32-CHAR-HEX)', 'رمز التتبع (AND-XXXXXXXX)'))),
                  const SizedBox(height: 10),
                  TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('Téléphone utilisé pour la réservation', 'Phone used for the booking', 'الهاتف المستخدم في الحجز'))),
                  const SizedBox(height: 16),
                  Row(children: [
                    for (var i = 1; i <= 5; i++)
                      IconButton(
                        onPressed: () => setState(() => _rating = i),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                        icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded, color: AppColors.brass, size: 34),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  TextField(controller: _comment, maxLines: 3, maxLength: 400, decoration: InputDecoration(labelText: t('Votre commentaire (facultatif)', 'Your comment (optional)', 'تعليقك (اختياري)'))),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(color: Color(0xFF9F3028), fontSize: 12.5))),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _sending ? null : () => Navigator.pop(context), child: Text(_done ? t('Fermer', 'Close', 'إغلاق') : t('Annuler', 'Cancel', 'إلغاء'))),
        if (!_done)
          FilledButton(
            onPressed: _sending ? null : _send,
            style: FilledButton.styleFrom(backgroundColor: AppColors.forest),
            child: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(t('Envoyer', 'Send', 'إرسال')),
          ),
      ],
    );
  }
}
