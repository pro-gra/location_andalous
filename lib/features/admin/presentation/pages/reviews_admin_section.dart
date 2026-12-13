import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../reviews/presentation/widgets/reviews_section.dart' show StarRow;
import 'admin_error_box.dart';

/// "Avis": customers' reviews wait here until the owner approves them.
class ReviewsAdminSection extends StatelessWidget {
  const ReviewsAdminSection({super.key});

  Future<void> _set(BuildContext context, DocumentReference<Map<String, dynamic>> ref, String status) async {
    try {
      await ref.update({'status': status});
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(explainAdminError(e)), backgroundColor: const Color(0xFF9F3028)));
    }
  }

  Future<void> _delete(BuildContext context, DocumentReference<Map<String, dynamic>> ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer cet avis ?'),
        content: const Text('Il sera définitivement supprimé. Le client ne pourra pas en publier un autre pour cette location, sauf si vous masquez l’avis au lieu de le supprimer.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer'))],
      ),
    );
    if (ok != true) return;
    try {
      await ref.delete();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(explainAdminError(e)), backgroundColor: const Color(0xFF9F3028)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Avis clients', style: TextStyle(color: AppColors.ink, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.6)),
      const SizedBox(height: 7),
      const Text('Seuls les clients ayant terminé une location peuvent écrire un avis. Approuvez-le pour qu’il apparaisse sur le site.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6)),
      const SizedBox(height: 20),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('reviews').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return AdminErrorBox(error: snapshot.error, onRetry: () {});
          if (!snapshot.hasData) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
          final docs = [...snapshot.data!.docs];
          docs.sort((a, b) {
            final x = a.data()['createdAt'];
            final y = b.data()['createdAt'];
            return x is Timestamp && y is Timestamp ? y.compareTo(x) : 0;
          });
          if (docs.isEmpty) {
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
              child: const Text('Aucun avis pour le moment.', style: TextStyle(color: AppColors.muted)),
            );
          }
          return Column(children: [
            for (final doc in docs)
              Builder(builder: (context) {
                final d = doc.data();
                final status = d['status'] as String? ?? 'pending';
                final (label, color) = switch (status) {
                  'approved' => ('Publié', const Color(0xFF376B4E)),
                  'hidden' => ('Masqué', AppColors.muted),
                  _ => ('À valider', const Color(0xFF9A6A1E)),
                };
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      StarRow(rating: (d['rating'] as num?)?.toDouble() ?? 0),
                      Text('${d['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
                      if ((d['modelName'] ?? '').toString().isNotEmpty) Text('· ${d['modelName']}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                      Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)), child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800))),
                    ]),
                    if ((d['comment'] ?? '').toString().trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text('${d['comment']}', style: const TextStyle(color: AppColors.ink, fontSize: 13.5, height: 1.55)),
                    ],
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (status != 'approved') FilledButton.icon(onPressed: () => _set(context, doc.reference, 'approved'), icon: const Icon(Icons.check_rounded, size: 17), label: const Text('Publier'), style: FilledButton.styleFrom(backgroundColor: AppColors.forest)),
                      if (status != 'hidden') OutlinedButton.icon(onPressed: () => _set(context, doc.reference, 'hidden'), icon: const Icon(Icons.visibility_off_outlined, size: 17), label: const Text('Masquer')),
                      TextButton.icon(onPressed: () => _delete(context, doc.reference), icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFF9F3028)), label: const Text('Supprimer', style: TextStyle(color: Color(0xFF9F3028)))),
                    ]),
                  ]),
                );
              }),
          ]);
        },
      ),
    ]);
  }
}
