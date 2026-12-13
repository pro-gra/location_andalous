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
  final List<TextEditingController> _dayControllers = [];
  final List<TextEditingController> _percentControllers = [];
  List<Map<String, dynamic>> _reviews = [];
  bool _pricingLoading = true;
  bool _reviewsLoading = true;
  bool _saving = false;
  String? _pricingError;
  String? _reviewsError;

  @override
  void initState() {
    super.initState();
    _loadPricing();
    _loadReviews();
  }

  @override
  void dispose() {
    for (final controller in [..._dayControllers, ..._percentControllers]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _replaceTiers(List<Map<String, dynamic>> tiers) {
    for (final controller in [..._dayControllers, ..._percentControllers]) {
      controller.dispose();
    }
    _dayControllers
      ..clear()
      ..addAll(tiers.map((tier) => TextEditingController(text: '${tier['minDays']}')));
    _percentControllers
      ..clear()
      ..addAll(tiers.map((tier) => TextEditingController(text: '${tier['percent']}')));
    _tiers
      ..clear()
      ..addAll(tiers);
  }

  Future<void> _loadPricing() async {
    if (mounted) setState(() { _pricingLoading = true; _pricingError = null; });
    try {
      final result = await _functions.httpsCallable('listAdminRentalPricing').call();
      final data = Map<String, dynamic>.from(result.data as Map);
      final tiers = (data['discountTiers'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _replaceTiers(tiers);
        _pricingLoading = false;
      });
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() {
        _pricingLoading = false;
        _pricingError = '${e.code}: ${e.message ?? 'Erreur Firebase Functions inconnue'}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _pricingLoading = false; _pricingError = e.toString(); });
    }
  }

  Future<void> _loadReviews() async {
    if (mounted) setState(() { _reviewsLoading = true; _reviewsError = null; });
    try {
      final result = await _functions.httpsCallable('listAdminReviews').call();
      final data = Map<String, dynamic>.from(result.data as Map);
      final rows = (data['reviews'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      setState(() { _reviews = rows; _reviewsLoading = false; });
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() {
        _reviewsLoading = false;
        _reviewsError = '${e.code}: ${e.message ?? 'Erreur Firebase Functions inconnue'}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _reviewsLoading = false; _reviewsError = e.toString(); });
    }
  }

  Future<void> _save() async {
    for (var i = 0; i < _tiers.length; i++) {
      _tiers[i]['minDays'] = _dayControllers[i].text.trim();
      _tiers[i]['percent'] = _percentControllers[i].text.trim();
    }
    final seen = <int>{};
    for (final tier in _tiers) {
      final days = int.tryParse('${tier['minDays']}');
      final percent = double.tryParse('${tier['percent']}');
      if (days == null || days < 2 || days > 90 || percent == null ||
          !percent.isFinite || percent < 0 || percent > 70 || !seen.add(days)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Durées uniques de 2 à 90 jours et remises de 0 à 70 % requises.'),
        ));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await _functions.httpsCallable('updateRentalDiscounts').call({
        'discountTiers': _tiers.map((tier) => {
          'minDays': int.parse('${tier['minDays']}'),
          'percent': double.parse('${tier['percent']}'),
          'enabled': tier['enabled'] != false,
        }).toList(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Les remises sont enregistrées pour les nouveaux devis.'),
      ));
      await _loadPricing();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${e.code}: ${e.message ?? 'Enregistrement impossible.'}'),
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _addTier() {
    setState(() {
      _tiers.add({'minDays': '21', 'percent': '0', 'enabled': true});
      _dayControllers.add(TextEditingController(text: '21'));
      _percentControllers.add(TextEditingController(text: '0'));
    });
  }

  void _removeTier(int index) {
    setState(() {
      _dayControllers.removeAt(index).dispose();
      _percentControllers.removeAt(index).dispose();
      _tiers.removeAt(index);
    });
  }

  Future<void> _moderate(String id, String status) async {
    try {
      await _functions.httpsCallable('moderateCustomerReview').call({
        'reviewId': id,
        'status': status,
      });
      await _loadReviews();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${e.code}: ${e.message ?? 'Action impossible.'}'),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Tarifs, remises et avis clients', style: TextStyle(
        fontSize: 25, fontWeight: FontWeight.w900, color: Color(0xFF173C35),
      )),
      const SizedBox(height: 7),
      const Text(
        'Définissez les remises automatiques et validez les avis des clients.',
        style: TextStyle(color: Color(0xFF718078), height: 1.5),
      ),
      const SizedBox(height: 20),
      _panel('REMISES POUR LES LOCATIONS LONGUE DURÉE', _pricingContent()),
      const SizedBox(height: 18),
      _panel('AVIS CLIENTS À MODÉRER', _reviewsContent()),
    ],
  );

  Widget _pricingContent() {
    if (_pricingLoading) return const Center(child: CircularProgressIndicator());
    if (_pricingError != null) return _loadError(_pricingError!, _loadPricing);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text(
        'Modifiez les jours et le pourcentage. Le palier le plus élevé atteint s’applique automatiquement.',
        style: TextStyle(fontSize: 12, color: Color(0xFF718078)),
      ),
      const SizedBox(height: 14),
      if (_tiers.isEmpty)
        const Text('Aucun palier configuré. Ajoutez votre première remise.'),
      for (var i = 0; i < _tiers.length; i++) _tierRow(i),
      OutlinedButton.icon(
        onPressed: _addTier,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter un palier'),
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Enregistrement…' : 'Enregistrer les remises'),
        ),
      ),
    ]);
  }

  Widget _reviewsContent() {
    if (_reviewsLoading) return const Center(child: CircularProgressIndicator());
    if (_reviewsError != null) return _loadError(_reviewsError!, _loadReviews);
    if (_reviews.isEmpty) {
      return const Text('Aucun avis reçu pour le moment.', style: TextStyle(color: Color(0xFF718078)));
    }
    return Column(children: [for (final review in _reviews) _reviewCard(review)]);
  }

  Widget _loadError(String error, Future<void> Function() retry) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(error, style: const TextStyle(color: Colors.red, fontSize: 12)),
      TextButton.icon(
        onPressed: retry,
        icon: const Icon(Icons.refresh),
        label: const Text('Réessayer'),
      ),
    ],
  );

  Widget _tierRow(int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Expanded(
          flex: 3,
          child: TextField(
            controller: _dayControllers[index],
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'À partir de (jours)', suffixText: 'jours', isDense: true),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: TextField(
            controller: _percentControllers[index],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Remise', suffixText: '%', isDense: true),
          ),
        ),
        IconButton(
          tooltip: 'Supprimer ce palier',
          onPressed: () => _removeTier(index),
          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
        ),
      ]),
    );
  }

  Widget _reviewCard(Map<String, dynamic> review) {
    final status = '${review['status'] ?? 'pending'}';
    final rating = (review['rating'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8F6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E9E5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(
            '${review['customerName'] ?? 'Client'} · ${review['modelName'] ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          )),
          Text(List.filled(rating, '★').join(), style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 17)),
        ]),
        if ('${review['comment'] ?? ''}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text('${review['comment']}', style: const TextStyle(fontSize: 12, height: 1.5)),
          ),
        const SizedBox(height: 8),
        Row(children: [
          Text(
            status == 'published' ? 'Publié' : status == 'rejected' ? 'Refusé' : 'En attente',
            style: const TextStyle(fontSize: 11, color: Color(0xFF718078)),
          ),
          const Spacer(),
          if (status != 'published')
            TextButton(onPressed: () => _moderate('${review['id']}', 'published'), child: const Text('Publier')),
          if (status != 'rejected')
            TextButton(
              onPressed: () => _moderate('${review['id']}', 'rejected'),
              child: const Text('Refuser', style: TextStyle(color: Colors.redAccent)),
            ),
        ]),
      ]),
    );
  }

  Widget _panel(String title, Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE5E9E5)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(
        color: Color(0xFFB58A4A), fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w900,
      )),
      const SizedBox(height: 14),
      child,
    ]),
  );
}
