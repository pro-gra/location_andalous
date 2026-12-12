import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

class CommercialSettingsSection extends StatefulWidget {
  const CommercialSettingsSection({super.key});
  @override
  State<CommercialSettingsSection> createState() => _CommercialSettingsSectionState();
}

class _CommercialSettingsSectionState extends State<CommercialSettingsSection> {
  final _functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
  final List<Map<String, dynamic>> _tiers = [];
  List<Map<String, dynamic>> _reviews = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _functions.httpsCallable('listAdminRentalPricing').call(),
        _functions.httpsCallable('listAdminReviews').call(),
      ]);
      final pricing = Map<String, dynamic>.from(results[0].data as Map);
      final tiers = (pricing['discountTiers'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final reviews = (results[1].data as Map)['reviews'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _tiers..clear()..addAll(tiers);
        _reviews = reviews.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    }
  }

  Future<void> _save() async {
    final seen = <int>{};
    for (final tier in _tiers) {
      final days = int.tryParse('${tier['minDays']}');
      final percent = double.tryParse('${tier['percent']}');
      if (days == null || days < 2 || days > 90 || percent == null || percent < 0 || percent > 70 || !seen.add(days)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vérifiez les durées uniques (2 à 90 jours) et les remises (0 à 70 %).')));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await _functions.httpsCallable('updateRentalDiscounts').call({
        'discountTiers': _tiers.map((t) => {
          'minDays': int.parse('${t['minDays']}'),
          'percent': double.parse('${t['percent']}'),
          'enabled': t['enabled'] != false,
        }).toList(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Les remises sont enregistrées et appliquées aux nouveaux devis.')));
      await _load();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Enregistrement impossible.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _moderate(String id, String status) async {
    try {
      await _functions.httpsCallable('moderateCustomerReview').call({'reviewId': id, 'status': status});
      await _load();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Action impossible.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: Padding(padding: EdgeInsets.all(50), child: CircularProgressIndicator()));
    if (_error != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Tarifs, remises et avis clients', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12), Text(_error!, style: const TextStyle(color: Colors.red)),
      TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Réessayer')),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Tarifs, remises et avis clients', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: Color(0xFF173C35))),
      const SizedBox(height: 7),
      const Text('Définissez les remises qui seront automatiquement calculées dans les devis en ligne. Les avis sont publiés uniquement après votre validation.', style: TextStyle(color: Color(0xFF718078), height: 1.5)),
      const SizedBox(height: 20),
      _panel('REMISES POUR LES LOCATIONS LONGUE DURÉE', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Le palier le plus élevé atteint s’applique automatiquement au montant total de la location.', style: TextStyle(fontSize: 12, color: Color(0xFF718078))),
        const SizedBox(height: 12),
        for (var i = 0; i < _tiers.length; i++) _tierRow(i),
        OutlinedButton.icon(onPressed: () => setState(() => _tiers.add({'minDays': 21, 'percent': 0, 'enabled': true})), icon: const Icon(Icons.add), label: const Text('Ajouter un palier')),
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerRight, child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_outlined),
          label: const Text('Enregistrer les remises'),
        )),
      ])),
      const SizedBox(height: 18),
      _panel('AVIS CLIENTS À MODÉRER', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_reviews.isEmpty) const Text('Aucun avis reçu pour le moment.', style: TextStyle(color: Color(0xFF718078))),
        for (final review in _reviews) _reviewCard(review),
      ])),
    ]);
  }

  Widget _tierRow(int index) {
    final tier = _tiers[index];
    final days = TextEditingController(text: '${tier['minDays']}');
    final percent = TextEditingController(text: '${tier['percent']}');
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [
      Expanded(child: TextField(controller: days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'À partir de (jours)', isDense: true), onChanged: (v) => tier['minDays'] = v)),
      const SizedBox(width: 10),
      Expanded(child: TextField(controller: percent, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Remise (%)', isDense: true), onChanged: (v) => tier['percent'] = v)),
      const SizedBox(width: 8),
      IconButton(tooltip: 'Supprimer ce palier', onPressed: () => setState(() => _tiers.removeAt(index)), icon: const Icon(Icons.delete_outline, color: Colors.redAccent)),
    ]));
  }

  Widget _reviewCard(Map<String, dynamic> review) {
    final status = '${review['status'] ?? 'pending'}';
    final rating = (review['rating'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF7F8F6), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE5E9E5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${review['customerName'] ?? 'Client'} · ${review['modelName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800))),
          Text(List.filled(rating, '★').join(), style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 17)),
        ]),
        if ('${review['comment'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 7), child: Text('${review['comment']}', style: const TextStyle(fontSize: 12, height: 1.5))),
        const SizedBox(height: 8),
        Row(children: [
          Text(status == 'published' ? 'Publié' : status == 'rejected' ? 'Refusé' : 'En attente', style: const TextStyle(fontSize: 11, color: Color(0xFF718078))),
          const Spacer(),
          if (status != 'published') TextButton(onPressed: () => _moderate('${review['id']}', 'published'), child: const Text('Publier')),
          if (status != 'rejected') TextButton(onPressed: () => _moderate('${review['id']}', 'rejected'), child: const Text('Refuser', style: TextStyle(color: Colors.redAccent))),
        ]),
      ]),
    );
  }

  Widget _panel(String title, Widget child) => Container(
    width: double.infinity, padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E9E5))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
      const SizedBox(height: 14), child,
    ]),
  );
}
