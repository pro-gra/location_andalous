import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import 'admin_error_box.dart';

/// Business analytics computed from the agency's own bookings.
class AnalyticsSection extends StatefulWidget {
  const AnalyticsSection({super.key});

  @override
  State<AnalyticsSection> createState() => _AnalyticsSectionState();
}

class _AnalyticsSectionState extends State<AnalyticsSection> {
  static const _revenueStatuses = {'confirmed', 'active', 'completed'};
  static const _statusLabels = {
    'pending_review': 'En attente',
    'confirmed': 'Confirmées',
    'active': 'En cours',
    'completed': 'Terminées',
    'rejected': 'Refusées',
    'cancelled': 'Annulées',
  };
  static const _statusColors = {
    'pending_review': Color(0xFFB58A4A),
    'confirmed': Color(0xFF245B4B),
    'active': Color(0xFF3B6EA8),
    'completed': Color(0xFF6F8F83),
    'rejected': Color(0xFF9F3028),
    'cancelled': Color(0xFFA8A8A0),
  };

  final _functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
  bool _loading = true;
  Object? _error;
  List<Map<String, dynamic>> _bookings = [];
  int _vehicleCount = 0;
  int _days = 90; // 0 = all time

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _functions.httpsCallable('listAdminBookings').call({'limit': 250}),
        _functions.httpsCallable('listAdminVehicles').call(),
      ]);
      if (!mounted) return;
      setState(() {
        _bookings = [for (final b in ((results[0].data as Map)['bookings'] as List? ?? const [])) Map<String, dynamic>.from(b as Map)];
        _vehicleCount = ((results[1].data as Map)['vehicles'] as List? ?? const []).length;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e; });
    }
  }

  DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v.toString());
  num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

  String _mad(num v) {
    final s = v.round().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
      b.write(s[i]);
    }
    return '$b MAD';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Padding(padding: EdgeInsets.all(60), child: Center(child: CircularProgressIndicator()));
    if (_error != null) return AdminErrorBox(error: _error, onRetry: _load, title: 'Analyses indisponibles');

    final now = DateTime.now();
    final since = _days == 0 ? null : now.subtract(Duration(days: _days));
    final list = _bookings.where((b) {
      final d = _date(b['createdAt']) ?? _date(b['startDate']);
      return since == null || d == null || d.isAfter(since);
    }).toList();

    final real = list.where((b) => _revenueStatuses.contains(b['status'])).toList();
    final revenue = real.fold<num>(0, (sum, b) => sum + _num(b['estimatedTotalMad']));
    final totalDays = real.fold<num>(0, (sum, b) => sum + _num(b['rentalDays']));
    final conversion = list.isEmpty ? 0 : real.length / list.length * 100;
    final avgBasket = real.isEmpty ? 0 : revenue / real.length;
    final avgDays = real.isEmpty ? 0 : totalDays / real.length;

    // Cars on the road today.
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final onRoad = _bookings.where((b) {
      if (b['status'] != 'confirmed' && b['status'] != 'active') return false;
      final s = '${b['startDate']}';
      final e = '${b['endDate']}';
      return s.compareTo(today) <= 0 && e.compareTo(today) >= 0;
    }).length;
    final occupancy = _vehicleCount == 0 ? 0 : (onRoad / _vehicleCount * 100).clamp(0, 100);

    // Revenue per month, last 6 months (by rental start date).
    final months = <String, num>{};
    for (var i = 5; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i, 1);
      months['${m.year}-${m.month.toString().padLeft(2, '0')}'] = 0;
    }
    for (final b in _bookings.where((b) => _revenueStatuses.contains(b['status']))) {
      final k = '${b['startDate']}'.length >= 7 ? '${b['startDate']}'.substring(0, 7) : '';
      if (months.containsKey(k)) months[k] = months[k]! + _num(b['estimatedTotalMad']);
    }

    final byModel = <String, (int, num)>{};
    for (final b in real) {
      final name = '${b['modelName'] ?? b['modelId'] ?? '—'}';
      final cur = byModel[name] ?? (0, 0);
      byModel[name] = (cur.$1 + 1, cur.$2 + _num(b['estimatedTotalMad']));
    }
    final modelRows = byModel.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));

    final statusCount = <String, int>{};
    for (final b in list) {
      statusCount['${b['status']}'] = (statusCount['${b['status']}'] ?? 0) + 1;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Text('Analyses', style: TextStyle(color: AppColors.ink, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.6))),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 30, label: Text('30 j')),
            ButtonSegment(value: 90, label: Text('90 j')),
            ButtonSegment(value: 0, label: Text('Tout')),
          ],
          selected: {_days},
          onSelectionChanged: (v) => setState(() => _days = v.first),
        ),
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
      ]),
      const SizedBox(height: 4),
      const Text('Calculé à partir de vos demandes et réservations. Seules les réservations confirmées, en cours ou terminées comptent dans le chiffre d’affaires.',
          style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5)),
      const SizedBox(height: 18),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _kpi('Chiffre d’affaires', _mad(revenue), Icons.payments_outlined),
        _kpi('Demandes reçues', '${list.length}', Icons.inbox_outlined),
        _kpi('Locations réalisées', '${real.length}', Icons.check_circle_outline),
        _kpi('Taux de confirmation', '${conversion.toStringAsFixed(0)} %', Icons.trending_up_rounded),
        _kpi('Panier moyen', _mad(avgBasket), Icons.shopping_bag_outlined),
        _kpi('Durée moyenne', '${avgDays.toStringAsFixed(1)} jours', Icons.timelapse_rounded),
        _kpi('Occupation aujourd’hui', '$onRoad / $_vehicleCount (${occupancy.toStringAsFixed(0)} %)', Icons.directions_car_outlined),
      ]),
      const SizedBox(height: 18),
      _card('CHIFFRE D’AFFAIRES · 6 DERNIERS MOIS', _monthBars(months)),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 820;
        final a = _card('PERFORMANCE PAR MODÈLE', _modelBars(modelRows));
        final b = _card('STATUT DES DEMANDES', _statusBar(statusCount));
        return wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)])
            : Column(children: [a, const SizedBox(height: 14), b]);
      }),
    ]);
  }

  Widget _kpi(String label, String value, IconData icon) => Container(
        width: 232,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: AppColors.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
              const SizedBox(height: 3),
              Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w900)),
            ]),
          ),
        ]),
      );

  Widget _card(String title, Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          child,
        ]),
      );

  Widget _monthBars(Map<String, num> months) {
    final max = months.values.fold<num>(0, (m, v) => v > m ? v : m);
    const names = ['Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc'];
    return SizedBox(
      height: 190,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final e in months.entries)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(e.value == 0 ? '' : _mad(e.value), style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: max == 0 ? 0 : (e.value / max).toDouble()),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Container(
                    height: 6 + 120 * v,
                    decoration: BoxDecoration(color: v == 0 ? AppColors.border : AppColors.green, borderRadius: BorderRadius.circular(6)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(names[int.parse(e.key.substring(5)) - 1], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _modelBars(List<MapEntry<String, (int, num)>> rows) {
    if (rows.isEmpty) return const Text('Pas encore de location confirmée sur cette période.', style: TextStyle(color: AppColors.muted, fontSize: 12));
    final max = rows.first.value.$2;
    return Column(children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(r.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
              Text('${r.value.$1} loc. · ${_mad(r.value.$2)}', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
            ]),
            const SizedBox(height: 5),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: max == 0 ? 0 : (r.value.$2 / max).toDouble()),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: v, minHeight: 9, backgroundColor: AppColors.paleGreen, color: AppColors.gold),
              ),
            ),
          ]),
        ),
    ]);
  }

  Widget _statusBar(Map<String, int> counts) {
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return const Text('Aucune demande sur cette période.', style: TextStyle(color: AppColors.muted, fontSize: 12));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Row(children: [
          for (final e in counts.entries)
            Expanded(flex: e.value, child: Container(height: 16, color: _statusColors[e.key] ?? AppColors.muted)),
        ]),
      ),
      const SizedBox(height: 14),
      for (final e in counts.entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: _statusColors[e.key] ?? AppColors.muted, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(child: Text(_statusLabels[e.key] ?? e.key, style: const TextStyle(fontSize: 12))),
            Text('${e.value}  (${(e.value / total * 100).toStringAsFixed(0)} %)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
        ),
    ]);
  }
}
