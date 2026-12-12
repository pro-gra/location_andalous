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

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _load(),
    builder: (context, snapshot) {
      final reviews = snapshot.data ?? const <Map<String, dynamic>>[];
      if (reviews.isEmpty && !snapshot.hasError) {
        return const SizedBox.shrink();
      }
      return Container(
        width: double.infinity,
        color: const Color(0xFFF7F5EF),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 54),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('AVIS DE NOS CLIENTS', style: TextStyle(color: Color(0xFFB58A4A), fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              const Text('Ils ont voyagé avec nous.', style: TextStyle(color: Color(0xFF173C35), fontSize: 30, fontWeight: FontWeight.w900)),
              const SizedBox(height: 20),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.hasError)
                const Text('Les avis seront bientôt disponibles.', style: TextStyle(color: Color(0xFF718078)))
              else
                Wrap(spacing: 14, runSpacing: 14, children: [
                  for (final review in reviews)
                    SizedBox(
                      width: 340,
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE7E2D8))),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(List.filled((review['rating'] as num?)?.toInt() ?? 0, '★').join(), style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 19, letterSpacing: 2)),
                          const SizedBox(height: 10),
                          Text('${review['comment'] ?? ''}', style: const TextStyle(color: Color(0xFF35443D), height: 1.6, fontSize: 13)),
                          const SizedBox(height: 14),
                          Text('${review['customerName'] ?? 'Client vérifié'}', style: const TextStyle(color: Color(0xFF173C35), fontWeight: FontWeight.w900)),
                          Text('${review['modelName'] ?? 'Location'}', style: const TextStyle(color: Color(0xFF718078), fontSize: 11)),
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
