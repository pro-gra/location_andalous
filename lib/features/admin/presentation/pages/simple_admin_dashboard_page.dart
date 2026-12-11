import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

/// A deliberately simple agency console: bookings and the physical fleet are
/// the primary workflows. Vehicle selection remains automatic in the backend.
class SimpleAdminDashboardPage extends StatefulWidget {
  const SimpleAdminDashboardPage({super.key});

  @override
  State<SimpleAdminDashboardPage> createState() => _SimpleAdminDashboardPageState();
}

class _SimpleAdminDashboardPageState extends State<SimpleAdminDashboardPage> {
  final _functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
  int _tab = 0;
  bool _loading = true;
  bool _working = false;
  String? _error;
  List<Map<String, dynamic>> _bookings = [];
  List<Map<String, dynamic>> _vehicles = [];
  List<Map<String, dynamic>> _models = [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _functions.httpsCallable('listAdminBookings').call({'limit': 250}),
        _functions.httpsCallable('listAdminVehicles').call(),
        _functions.httpsCallable('listAdminModels').call(),
      ]);
      if (!mounted) return;
      setState(() {
        _bookings = _mapList((results[0].data as Map)['bookings']);
        _vehicles = _mapList((results[1].data as Map)['vehicles']);
        _models = _mapList((results[2].data as Map)['models']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = _friendlyError(e); _loading = false; });
    }
  }

  List<Map<String, dynamic>> _mapList(dynamic value) =>
      (value as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  String _friendlyError(Object error) {
    if (error is FirebaseFunctionsException) {
      return error.message ?? 'Impossible de charger les données de l’agence.';
    }
    return 'Impossible de charger les données. Vérifiez votre connexion puis réessayez.';
  }

  String _modelName(String? id) {
    if (id == null) return 'Véhicule';
    for (final model in _models) {
      if (model['id']?.toString() == id) return model['name']?.toString() ?? id;
    }
    const known = {
      'dacia-logan': 'Dacia Logan',
      'dacia-sandero': 'Dacia Sandero',
      'peugeot-208': 'Peugeot 208',
      'renault-clio-5': 'Renault Clio 5',
      'mg-zs': 'MG ZS',
    };
    return known[id] ?? id;
  }

  int _count(String status) => _bookings.where((b) => b['status'] == status).length;
  int get _availableCars => _vehicles.where((v) => v['status'] == 'available').length;

  Future<void> _bookingAction(Map<String, dynamic> booking, String status) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await _functions.httpsCallable('updateBookingStatus').call({
        'bookingId': booking['id'],
        'status': status,
      });
      await _refresh();
      if (!mounted) return;
      Map<String, dynamic>? updated;
      for (final item in _bookings) {
        if (item['id'] == booking['id']) { updated = item; break; }
      }
      final plate = updated?['vehicleRegistration']?.toString();
      final message = status == 'confirmed'
          ? (plate == null || plate.isEmpty
              ? 'Réservation confirmée.'
              : 'Réservation confirmée — $plate.')
          : 'Demande refusée.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      final message = e.code == 'failed-precondition' || e.code == 'already-exists'
          ? 'Aucune voiture de ce modèle n’est libre sur toute cette période. La demande reste en attente.'
          : (e.message ?? 'Action impossible.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Action impossible. Réessayez.')));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _changeCarStatus(Map<String, dynamic> vehicle, String status) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await _functions.httpsCallable('upsertVehicle').call({
        'registrationNumber': vehicle['registrationNumber'],
        'modelId': vehicle['modelId'],
        'status': status,
        'color': vehicle['color'],
        'currentMileage': vehicle['currentMileage'],
      });
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('État du véhicule mis à jour.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F3),
      body: SafeArea(
        child: Column(children: [
          _header(),
          if (!_loading && _error == null) _navigation(),
          Expanded(child: _body()),
        ]),
      ),
    );
  }

  Widget _header() => Container(
    padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
    color: const Color(0xFF173C35),
    child: Row(children: [
      Container(
        width: 42, height: 42,
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(13)),
        child: const Icon(Icons.directions_car_filled_rounded, color: Color(0xFFE0C58F)),
      ),
      const SizedBox(width: 12),
      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ANDALOUSS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
        Text('GESTION DE L’AGENCE', style: TextStyle(color: Color(0xFFB7C9C1), fontSize: 9, letterSpacing: 1.4)),
      ])),
      IconButton(tooltip: 'Actualiser', onPressed: _loading ? null : _refresh, icon: const Icon(Icons.refresh_rounded, color: Colors.white)),
      IconButton(tooltip: 'Déconnexion', onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout_rounded, color: Colors.white70)),
    ]),
  );

  Widget _navigation() => Container(
    color: Colors.white,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    child: Row(children: [
      _tabButton(0, 'Vue générale', Icons.dashboard_outlined),
      const SizedBox(width: 8),
      _tabButton(1, 'Réservations', Icons.event_note_outlined, badge: _count('pending_review')),
      const SizedBox(width: 8),
      _tabButton(2, 'Voitures', Icons.directions_car_outlined),
      const Spacer(),
      Text('${_vehicles.length} véhicules', style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );

  Widget _tabButton(int index, String label, IconData icon, {int badge = 0}) {
    final selected = _tab == index;
    return TextButton(
      onPressed: () => setState(() => _tab = index),
      style: TextButton.styleFrom(
        foregroundColor: selected ? Colors.white : const Color(0xFF45615A),
        backgroundColor: selected ? const Color(0xFF245448) : const Color(0xFFF2F5F2),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 17), const SizedBox(width: 7), Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        if (badge > 0) ...[
          const SizedBox(width: 7),
          Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), decoration: BoxDecoration(color: selected ? Colors.white24 : const Color(0xFFFFE7C2), borderRadius: BorderRadius.circular(20)), child: Text('$badge', style: TextStyle(color: selected ? Colors.white : const Color(0xFF8B5A17), fontSize: 10, fontWeight: FontWeight.w900))),
        ],
      ]),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: Color(0xFF245448)));
    if (_error != null) {
      return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_outlined, size: 42, color: Color(0xFF9F3028)),
          const SizedBox(height: 12),
          const Text('Données indisponibles', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Réessayer')),
        ]),
      )));
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(22),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1250),
          child: _tab == 1 ? _bookingsPage() : _tab == 2 ? _carsPage() : _overviewPage(),
        )),
      ),
    );
  }

  Widget _overviewPage() {
    final pending = _count('pending_review');
    final confirmed = _count('confirmed');
    final active = _count('active');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Bonjour 👋', style: TextStyle(color: Color(0xFF183C34), fontSize: 28, fontWeight: FontWeight.w900)),
      const SizedBox(height: 5),
      const Text('Voici ce qui se passe dans votre agence.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
      const SizedBox(height: 20),
      LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth > 850 ? 4 : c.maxWidth > 520 ? 2 : 1;
        final metrics = [
          _metric('Demandes à traiter', '$pending', Icons.mark_email_unread_outlined, const Color(0xFFFFF1D9)),
          _metric('Réservations confirmées', '$confirmed', Icons.event_available_outlined, const Color(0xFFE7F2EB)),
          _metric('Locations en cours', '$active', Icons.key_outlined, const Color(0xFFE9EFF8)),
          _metric('Voitures disponibles', '$_availableCars / ${_vehicles.length}', Icons.directions_car_outlined, const Color(0xFFE7F2EB)),
        ];
        return GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: cols, crossAxisSpacing: 13, mainAxisSpacing: 13, childAspectRatio: cols == 1 ? 4.2 : 1.75, children: metrics);
      }),
      const SizedBox(height: 24),
      _sectionTitle('Demandes récentes', 'Les nouvelles demandes sont affichées en premier.'),
      const SizedBox(height: 12),
      if (_bookings.isEmpty) _empty('Aucune réservation pour le moment.'),
      for (final b in _bookings.take(4)) Padding(padding: const EdgeInsets.only(bottom: 11), child: _bookingCard(b)),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(() => _tab = 1), icon: const Icon(Icons.arrow_forward), label: const Text('Toutes les réservations'))),
      const SizedBox(height: 18),
      _sectionTitle('État des voitures', 'Votre flotte physique, avec les immatriculations réelles.'),
      const SizedBox(height: 12),
      for (final v in _vehicles.take(5)) Padding(padding: const EdgeInsets.only(bottom: 9), child: _carCard(v, compact: true)),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(() => _tab = 2), icon: const Icon(Icons.arrow_forward), label: const Text('Gérer les voitures'))),
    ]);
  }

  Widget _bookingsPage() {
    final pending = _bookings.where((b) => b['status'] == 'pending_review').toList();
    final other = _bookings.where((b) => b['status'] != 'pending_review').toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Réservations', 'Confirmez ou refusez les demandes. Le système vérifie et choisit automatiquement une voiture libre.'),
      const SizedBox(height: 18),
      _sectionTitle('À traiter · ${pending.length}', ''),
      const SizedBox(height: 10),
      if (pending.isEmpty) _empty('Aucune demande en attente. Tout est à jour.'),
      for (final b in pending) Padding(padding: const EdgeInsets.only(bottom: 12), child: _bookingCard(b)),
      const SizedBox(height: 20),
      _sectionTitle('Historique', ''),
      const SizedBox(height: 10),
      for (final b in other) Padding(padding: const EdgeInsets.only(bottom: 10), child: _bookingCard(b)),
    ]);
  }

  Widget _bookingCard(Map<String, dynamic> b) {
    final status = b['status']?.toString() ?? 'unknown';
    final pending = status == 'pending_review';
    final plate = b['vehicleRegistration']?.toString();
    final customer = b['customerName']?.toString().trim();
    final phone = b['phone']?.toString();
    final price = b['estimatedTotalMad'] ?? b['totalMad'] ?? '—';
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE4EAE5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(_modelName(b['modelId']?.toString()), style: const TextStyle(color: Color(0xFF183C34), fontSize: 16, fontWeight: FontWeight.w900))),
          _statusPill(status),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 18, runSpacing: 9, children: [
          _info(Icons.person_outline, (customer == null || customer.isEmpty) ? 'Client' : customer),
          if (phone != null && phone.isNotEmpty) _info(Icons.phone_outlined, phone),
          _info(Icons.calendar_month_outlined, '${_date(b['startDate'])} → ${_date(b['endDate'])}'),
          _info(Icons.payments_outlined, '$price MAD'),
          if (b['deliveryLocation'] != null) _info(Icons.location_on_outlined, b['deliveryLocation'].toString()),
        ]),
        if (plate != null && plate.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), decoration: BoxDecoration(color: const Color(0xFFE9F3EC), borderRadius: BorderRadius.circular(10)), child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.directions_car_filled_outlined, color: Color(0xFF286247), size: 17),
            const SizedBox(width: 8),
            Text('Voiture confirmée : $plate', style: const TextStyle(color: Color(0xFF286247), fontSize: 12, fontWeight: FontWeight.w900)),
          ])),
        ],
        if (pending) ...[
          const SizedBox(height: 14),
          Wrap(spacing: 9, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: _working ? null : () => _bookingAction(b, 'confirmed'),
              icon: const Icon(Icons.check_circle_outline, size: 17),
              label: const Text('Confirmer la réservation'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF245448), foregroundColor: Colors.white),
            ),
            OutlinedButton.icon(
              onPressed: _working ? null : () => _bookingAction(b, 'rejected'),
              icon: const Icon(Icons.close_rounded, size: 17),
              label: const Text('Refuser'),
            ),
          ]),
        ],
      ]),
    );
  }

  Widget _carsPage() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _sectionTitle('Mes voitures', 'Chaque ligne correspond à une vraie voiture de votre flotte.'),
    const SizedBox(height: 15),
    LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 900 ? 2 : 1;
      return GridView.count(
        shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: cols, crossAxisSpacing: 13, mainAxisSpacing: 13,
        childAspectRatio: cols == 1 ? 3.2 : 2.9,
        children: [for (final v in _vehicles) _carCard(v)],
      );
    }),
  ]);

  Widget _carCard(Map<String, dynamic> v, {bool compact = false}) {
    final status = v['status']?.toString() ?? 'available';
    final id = v['id']?.toString() ?? '';
    final linked = _bookings.where((b) =>
      b['vehicleId']?.toString() == id && (b['status'] == 'confirmed' || b['status'] == 'active')
    ).toList();
    final next = linked.isEmpty ? null : linked.first;
    final registration = v['registrationNumber']?.toString() ?? id;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE4EAE5))),
      child: Row(children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFFEAF2EC), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.directions_car_filled_outlined, color: Color(0xFF245448), size: 25)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(_modelName(v['modelId']?.toString()), style: const TextStyle(color: Color(0xFF183C34), fontWeight: FontWeight.w900, fontSize: 14)),
          const SizedBox(height: 3),
          Text('$registration · ${v['color'] == 'Grey' ? 'Gris' : 'Noir'} · ${v['currentMileage'] ?? '—'} km', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
          if (next != null) Text('${next['customerName'] ?? 'Client'} · ${_date(next['startDate'])} → ${_date(next['endDate'])}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF45615A), fontSize: 10, fontWeight: FontWeight.w700)),
        ])),
        const SizedBox(width: 8),
        if (!compact) PopupMenuButton<String>(
          tooltip: 'Changer l’état',
          onSelected: (s) => _changeCarStatus(v, s),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'available', child: Text('Disponible')),
            PopupMenuItem(value: 'maintenance', child: Text('Maintenance')),
            PopupMenuItem(value: 'unavailable', child: Text('Indisponible')),
          ],
          child: Column(mainAxisSize: MainAxisSize.min, children: [ _statusPill(status), const SizedBox(height: 4), const Text('Modifier', style: TextStyle(color: AppColors.muted, fontSize: 9)) ]),
        ) else _statusPill(status),
      ]),
    );
  }

  Widget _metric(String label, String value, IconData icon, Color tint) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE4EAE5))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Row(children: [Expanded(child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700)),), Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: const Color(0xFF245448), size: 18))]),
      Text(value, style: const TextStyle(color: Color(0xFF183C34), fontSize: 27, fontWeight: FontWeight.w900)),
    ]),
  );

  Widget _sectionTitle(String title, String subtitle) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: const TextStyle(color: Color(0xFF183C34), fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -.4)),
    if (subtitle.isNotEmpty) ...[const SizedBox(height: 5), Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5))],
  ]);

  Widget _empty(String message) => Container(width: double.infinity, padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE4EAE5))), child: Text(message, style: const TextStyle(color: AppColors.muted, fontSize: 12)));

  Widget _info(IconData icon, String value) => Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, color: const Color(0xFFB18B4A), size: 15), const SizedBox(width: 6), Text(value, style: const TextStyle(color: AppColors.muted, fontSize: 11))]);

  Widget _statusPill(String status) {
    final label = switch (status) {
      'pending_review' => 'En attente',
      'confirmed' => 'Confirmée',
      'active' => 'En location',
      'completed' => 'Terminée',
      'rejected' => 'Refusée',
      'cancelled' => 'Annulée',
      'available' => 'Disponible',
      'maintenance' => 'Maintenance',
      'unavailable' => 'Indisponible',
      _ => status,
    };
    final color = switch (status) {
      'pending_review' => const Color(0xFF96621D),
      'confirmed' || 'available' => const Color(0xFF286247),
      'active' => const Color(0xFF315F99),
      'completed' => const Color(0xFF58645E),
      'rejected' || 'cancelled' || 'maintenance' || 'unavailable' => const Color(0xFF9B3B32),
      _ => const Color(0xFF58645E),
    };
    return Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(30)), child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900)));
  }

  String _date(dynamic value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString());
    if (date == null) return value.toString();
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }
}
