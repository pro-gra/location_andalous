import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../fleet/data/initial_fleet.dart';
import '../../../fleet/domain/entities/vehicle.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});
  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  int _section = 0;
  final _sections = const ['Vue générale', 'Réservations', 'Parc automobile', 'Calendrier flotte', 'Clients', 'Maintenance', 'Finances', 'Tarifs & catalogue'];
  final _icons = const [Icons.space_dashboard_outlined, Icons.event_note_outlined, Icons.directions_car_outlined, Icons.calendar_month_outlined, Icons.people_outline, Icons.build_outlined, Icons.payments_outlined, Icons.settings_outlined];

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 900;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(child: Row(children: [
        if (!compact) _sidebar(),
        Expanded(child: Column(children: [
          _topbar(compact),
          Expanded(child: _content()),
        ])),
      ])),
      drawer: compact ? Drawer(child: _sidebar()) : null,
    );
  }

  Widget _sidebar() => Container(
    width: 250,
    color: const Color(0xFF173C35),
    padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Container(width: 42, height: 42, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.directions_car_filled, color: Color(0xFFD4B77D))), const SizedBox(width: 11), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('ANDALOUSS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1.2)), Text('ESPACE ADMIN', style: TextStyle(color: Color(0xFFB7C9C1), fontSize: 9, letterSpacing: 1.3))]))]),
      const SizedBox(height: 34),
      const Text('GESTION DE L’AGENCE', style: TextStyle(color: Color(0xFF9DB7AC), fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      for (var i = 0; i < _sections.length; i++) _navItem(i),
      const Spacer(),
      Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08), borderRadius: BorderRadius.circular(13)), child: const Row(children: [Icon(Icons.lock_outline, color: Color(0xFFD4B77D), size: 17), SizedBox(width: 9), Expanded(child: Text('Accès administrateur à sécuriser avec Firebase Auth.', style: TextStyle(color: Colors.white70, fontSize: 10, height: 1.5)))])),
    ]),
  );

  Widget _navItem(int index) {
    final selected = _section == index;
    return Padding(padding: const EdgeInsets.only(bottom: 5), child: InkWell(
      onTap: () => setState(() => _section = index),
      borderRadius: BorderRadius.circular(11),
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), decoration: BoxDecoration(color: selected ? Colors.white.withValues(alpha: .14) : Colors.transparent, borderRadius: BorderRadius.circular(11)), child: Row(children: [Icon(_icons[index], color: selected ? const Color(0xFFE0C58F) : const Color(0xFFB7C9C1), size: 18), const SizedBox(width: 12), Expanded(child: Text(_sections[index], style: TextStyle(color: selected ? Colors.white : const Color(0xFFD7E1DC), fontSize: 12, fontWeight: selected ? FontWeight.w800 : FontWeight.w500))), if (selected) const Icon(Icons.chevron_right, color: Color(0xFFE0C58F), size: 17)])),
    ));
  }

  Widget _topbar(bool compact) => Container(
    height: 76,
    padding: const EdgeInsets.symmetric(horizontal: 24),
    decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: AppColors.border))),
    child: Row(children: [
      if (compact) Builder(builder: (context) => IconButton(onPressed: () => Scaffold.of(context).openDrawer(), icon: const Icon(Icons.menu))),
      Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_sections[_section], style: const TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w900)),
        const Text('STE : AUTO LOCATION ANDALOUSS', style: TextStyle(color: AppColors.muted, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
      ])),
      Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), decoration: BoxDecoration(color: const Color(0xFFFFF4E3), borderRadius: BorderRadius.circular(30)), child: const Row(children: [Icon(Icons.warning_amber_rounded, color: Color(0xFF9A6B22), size: 15), SizedBox(width: 6), Text('Mode aperçu', style: TextStyle(color: Color(0xFF8C642A), fontSize: 10, fontWeight: FontWeight.w800))])),
      IconButton(
        tooltip: 'Se déconnecter',
        onPressed: () => FirebaseAuth.instance.signOut(),
        icon: const Icon(Icons.logout_rounded, color: AppColors.muted),
      ),
      const SizedBox(width: 8),
      const CircleAvatar(radius: 17, backgroundColor: AppColors.paleGreen, child: Icon(Icons.person_outline, color: AppColors.green, size: 18)),
    ]),
  );

  Widget _content() => SingleChildScrollView(padding: const EdgeInsets.all(24), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1320), child: _sectionBody())));

  Widget _sectionBody() {
    switch (_section) {
      case 1: return _reservationsSection();
      case 2: return _fleetSection();
      case 3: return _calendarSection();
      case 4: return _customersSection();
      case 5: return _maintenanceSection();
      case 6: return _financeSection();
      case 7: return _pricingSection();
      default: return _overview();
    }
  }

  Future<Map<String, dynamic>> _loadReservations() async {
    final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
    final results = await Future.wait([
      functions.httpsCallable('listAdminBookings').call({'limit': 150}),
      functions.httpsCallable('listAdminVehicles').call(),
    ]);
    return {
      'bookings': List<Map<String, dynamic>>.from(
        (results[0].data as Map)['bookings'].map((e) => Map<String, dynamic>.from(e as Map)),
      ),
      'vehicles': List<Map<String, dynamic>>.from(
        (results[1].data as Map)['vehicles'].map((e) => Map<String, dynamic>.from(e as Map)),
      ),
    };
  }

  Widget _reservationsSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pageIntro('Demandes et réservations', 'Examinez les demandes clients, attribuez une immatriculation et suivez chaque dossier.'),
      const SizedBox(height: 20),
      FutureBuilder<Map<String, dynamic>>(
        future: _loadReservations(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(padding: EdgeInsets.all(50), child: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError) {
            return _panel('CONNEXION AUX RÉSERVATIONS', Text(
              'Impossible de charger les réservations. Vérifiez le déploiement des fonctions Firebase et les droits administrateur. ${snapshot.error}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6),
            ));
          }
          final bookings = snapshot.data!['bookings'] as List<Map<String, dynamic>>;
          final vehicles = snapshot.data!['vehicles'] as List<Map<String, dynamic>>;
          if (bookings.isEmpty) {
            return _panel('AUCUNE DEMANDE', const Text('Les nouvelles demandes envoyées depuis le site apparaîtront ici.', style: TextStyle(color: AppColors.muted, fontSize: 12)));
          }
          return Column(
            children: [
              for (final booking in bookings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _bookingCard(booking, vehicles),
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _bookingCard(Map<String, dynamic> booking, List<Map<String, dynamic>> vehicles) {
    final status = booking['status']?.toString() ?? 'unknown';
    final statusLabel = switch (status) {
      'pending_review' => 'À traiter',
      'confirmed' => 'Confirmée',
      'active' => 'En location',
      'completed' => 'Terminée',
      'rejected' => 'Refusée',
      'cancelled' => 'Annulée',
      _ => status,
    };
    final pending = status == 'pending_review';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(booking['modelName']?.toString() ?? 'Véhicule', style: const TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w900))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: pending ? const Color(0xFFFFF4E3) : AppColors.paleGreen, borderRadius: BorderRadius.circular(30)),
                child: Text(statusLabel, style: TextStyle(color: pending ? AppColors.brassDeep : AppColors.green, fontSize: 10, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              _bookingInfo(Icons.person_outline, booking['customerName']?.toString() ?? '—'),
              _bookingInfo(Icons.phone_outlined, booking['phone']?.toString() ?? '—'),
              _bookingInfo(Icons.calendar_today_outlined, '${booking['startDate']} → ${booking['endDate']}'),
              _bookingInfo(Icons.location_on_outlined, booking['deliveryLocation']?.toString() ?? '—'),
              _bookingInfo(Icons.payments_outlined, '${booking['estimatedTotalMad'] ?? '—'} MAD'),
              _bookingInfo(Icons.confirmation_number_outlined, booking['trackingCode']?.toString() ?? '—'),
            ],
          ),
          if ((booking['notes']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Note client : ${booking['notes']}', style: const TextStyle(color: AppColors.muted, fontSize: 11, height: 1.5)),
          ],
          if (booking['vehicleRegistration'] != null) ...[
            const SizedBox(height: 9),
            Text('Véhicule attribué : ${booking['vehicleRegistration']}', style: const TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w800)),
          ],
          if (pending) ...[
            const SizedBox(height: 15),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _processBooking(booking, 'rejected'),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Refuser'),
                ),
                FilledButton.icon(
                  onPressed: () => _confirmBooking(booking, vehicles),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Confirmer et attribuer'),
                ),
              ],
            ),
          ] else if (status == 'confirmed') ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => _processBooking(booking, 'active'),
              child: const Text('Remettre les clés · démarrer la location'),
            ),
          ] else if (status == 'active') ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => _processBooking(booking, 'completed'),
              child: const Text('Clôturer la location'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bookingInfo(IconData icon, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: AppColors.brass),
      const SizedBox(width: 6),
      Text(value, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
    ],
  );

  Future<void> _confirmBooking(Map<String, dynamic> booking, List<Map<String, dynamic>> vehicles) async {
    final candidates = vehicles.where((v) =>
      v['modelId'] == booking['modelId'] &&
      v['status'] != 'maintenance' &&
      v['status'] != 'unavailable'
    ).toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucun véhicule attribuable pour ce modèle.')));
      return;
    }
    String selectedId = candidates.first['id'].toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Attribuer un véhicule'),
          content: DropdownButtonFormField<String>(
            initialValue: selectedId,
            isExpanded: true,
            items: candidates.map((v) => DropdownMenuItem(
              value: v['id'].toString(),
              child: Text(v['registrationNumber'].toString()),
            )).toList(),
            onChanged: (value) {
              if (value != null) setDialogState(() => selectedId = value);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer')),
          ],
        ),
      ),
    );
    if (confirmed == true) await _processBooking(booking, 'confirmed', vehicleId: selectedId);
  }

  Future<void> _processBooking(Map<String, dynamic> booking, String status, {String? vehicleId}) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('updateBookingStatus')
          .call({
            'bookingId': booking['id'],
            'status': status,
            if (vehicleId != null) 'vehicleId': vehicleId,
          });
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Réservation mise à jour.')));
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Action impossible.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Une erreur est survenue.')));
    }
  }

  Widget _calendarSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pageIntro('Calendrier de la flotte', 'Locations confirmées et en cours. Les demandes en attente ne bloquent pas les véhicules.'),
      const SizedBox(height: 20),
      FutureBuilder<Map<String, dynamic>>(
        future: _loadReservations(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
          if (snapshot.hasError) return _panel('PLANNING', const Text('Impossible de charger le planning.', style: TextStyle(color: AppColors.muted)));
          final bookings = (snapshot.data!['bookings'] as List<Map<String, dynamic>>)
              .where((b) => b['status'] == 'confirmed' || b['status'] == 'active')
              .toList()
            ..sort((a, b) => (a['startDate'] ?? '').compareTo(b['startDate'] ?? ''));
          if (bookings.isEmpty) return _panel('PLANNING VIDE', const Text('Aucune location confirmée ou en cours.', style: TextStyle(color: AppColors.muted)));
          return Column(children: [
            for (final b in bookings)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                child: Row(children: [
                  Container(width: 5, height: 48, decoration: BoxDecoration(color: b['status'] == 'active' ? AppColors.brass : AppColors.green, borderRadius: BorderRadius.circular(4))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(b['modelName']?.toString() ?? 'Véhicule', style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w900)),
                    Text('${b['vehicleRegistration'] ?? 'Véhicule à attribuer'} · ${b['customerName'] ?? ''}', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                  ])),
                  Text('${b['startDate']}\n→ ${b['endDate']}', textAlign: TextAlign.end, style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w700, height: 1.5)),
                ]),
              ),
          ]);
        },
      ),
    ],
  );

  Widget _customersSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pageIntro('Clients', 'Coordonnées et historique des clients ayant envoyé une demande à l’agence.'),
      const SizedBox(height: 20),
      FutureBuilder<Map<String, dynamic>>(
        future: _loadReservations(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
          if (snapshot.hasError) return _panel('FICHIER CLIENTS', const Text('Impossible de charger les clients.', style: TextStyle(color: AppColors.muted)));
          final bookings = snapshot.data!['bookings'] as List<Map<String, dynamic>>;
          final unique = <String, Map<String, dynamic>>{};
          for (final b in bookings) {
            final phone = b['phone']?.toString() ?? '';
            if (phone.isNotEmpty) unique.putIfAbsent(phone, () => b);
          }
          if (unique.isEmpty) return _panel('AUCUN CLIENT', const Text('Les clients apparaîtront après leur première demande.', style: TextStyle(color: AppColors.muted)));
          return _panel('CLIENTS RÉCENTS · ${unique.length}', Column(children: [
            for (final b in unique.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(backgroundColor: AppColors.paleGreen, child: Icon(Icons.person_outline, color: AppColors.green)),
                title: Text(b['customerName']?.toString() ?? 'Client', style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: 13)),
                subtitle: Text('${b['phone']} · Dernière demande : ${b['createdAt'] ?? '—'}', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
                trailing: Text('${b['trackingCode'] ?? ''}', style: const TextStyle(color: AppColors.brassDeep, fontSize: 10, fontWeight: FontWeight.w800)),
              ),
          ]));
        },
      ),
    ],
  );

  Widget _maintenanceSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pageIntro('Maintenance et immobilisations', 'Planifiez les périodes pendant lesquelles un véhicule ne doit pas être attribué.'),
      const SizedBox(height: 14),
      Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _createMaintenance, icon: const Icon(Icons.add), label: const Text('Planifier une maintenance'))),
      const SizedBox(height: 14),
      FutureBuilder<dynamic>(
        future: FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('listAdminMaintenance').call(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
          if (snapshot.hasError) return _panel('MAINTENANCE', const Text('Impossible de charger les immobilisations.', style: TextStyle(color: AppColors.muted)));
          final records = List<Map<String, dynamic>>.from((snapshot.data.data as Map)['records'].map((e) => Map<String, dynamic>.from(e as Map)));
          if (records.isEmpty) return _panel('AUCUNE MAINTENANCE', const Text('Aucune immobilisation planifiée.', style: TextStyle(color: AppColors.muted)));
          return _panel('HISTORIQUE DES IMMOBILISATIONS', Column(children: [
            for (final r in records)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.build_circle_outlined, color: AppColors.brass),
                title: Text('${r['registrationNumber'] ?? ''} · ${r['reason'] ?? ''}', style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
                subtitle: Text('${r['startDate']} → ${r['endDate']}', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                trailing: Text(r['status']?.toString() ?? '', style: const TextStyle(color: AppColors.brassDeep, fontSize: 10)),
              ),
          ]));
        },
      ),
    ],
  );

  Future<void> _createMaintenance() async {
    final data = await _loadReservations();
    final vehicles = data['vehicles'] as List<Map<String, dynamic>>;
    if (vehicles.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Initialisez d’abord le parc automobile.')));
      return;
    }
    final reason = TextEditingController();
    String vehicleId = vehicles.first['id'].toString();
    DateTime start = DateTime.now();
    DateTime end = start.add(const Duration(days: 1));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Planifier une maintenance'),
        content: SizedBox(width: 420, child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: vehicleId,
              isExpanded: true,
              items: vehicles.map((v) => DropdownMenuItem(value: v['id'].toString(), child: Text('${v['registrationNumber']}'))).toList(),
              onChanged: (v) { if (v != null) setDialog(() => vehicleId = v); },
              decoration: const InputDecoration(labelText: 'Véhicule'),
            ),
            const SizedBox(height: 12),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'Motif de maintenance')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextButton(onPressed: () async { final d = await showDatePicker(context: ctx, initialDate: start, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 900))); if (d != null) setDialog(() => start = d); }, child: Text('Début : ${start.day}/${start.month}/${start.year}'))),
              Expanded(child: TextButton(onPressed: () async { final d = await showDatePicker(context: ctx, initialDate: end, firstDate: start.add(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 900))); if (d != null) setDialog(() => end = d); }, child: Text('Fin : ${end.day}/${end.month}/${end.year}'))),
            ]),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      )),
    );
    if (ok == true && reason.text.trim().isNotEmpty && end.isAfter(start)) {
      try {
        await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('createMaintenanceBlock').call({
          'vehicleId': vehicleId,
          'reason': reason.text.trim(),
          'startDate': '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
          'endDate': '${end.year.toString().padLeft(4, '0')}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}',
        });
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Maintenance non enregistrée : $e')));
      }
    }
    reason.dispose();
  }

  Widget _financeSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pageIntro('Finances', 'Registre des encaissements et des dépenses saisis par l’agence. Les montants sont en MAD.'),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(onPressed: () => _recordFinance('payment'), icon: const Icon(Icons.add), label: const Text('Enregistrer un paiement')),
        OutlinedButton.icon(onPressed: () => _recordFinance('expense'), icon: const Icon(Icons.remove), label: const Text('Ajouter une dépense')),
      ]),
      const SizedBox(height: 16),
      FutureBuilder<dynamic>(
        future: FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('listAdminFinance').call(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
          if (snapshot.hasError) return _panel('JOURNAL FINANCIER', const Text('Impossible de charger les opérations.', style: TextStyle(color: AppColors.muted)));
          final data = snapshot.data.data as Map;
          final payments = List<Map<String, dynamic>>.from(data['payments'].map((e) => Map<String, dynamic>.from(e as Map)));
          final expenses = List<Map<String, dynamic>>.from(data['expenses'].map((e) => Map<String, dynamic>.from(e as Map)));
          final income = payments.fold<double>(0, (sum, p) => sum + (p['amountMad'] as num).toDouble());
          final costs = expenses.fold<double>(0, (sum, p) => sum + (p['amountMad'] as num).toDouble());
          return Column(children: [
            LayoutBuilder(builder: (context, c) {
              final columns = c.maxWidth > 620 ? 3 : 1;
              return GridView.count(
                shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 12,
                childAspectRatio: columns == 1 ? 3.2 : 1.8,
                children: [
                  _metric('Encaissements enregistrés', '${income.toStringAsFixed(2)} MAD', 'Paiements saisis', Icons.south_west_rounded),
                  _metric('Dépenses enregistrées', '${costs.toStringAsFixed(2)} MAD', 'Dépenses saisies', Icons.north_east_rounded),
                  _metric('Solde net enregistré', '${(income - costs).toStringAsFixed(2)} MAD', 'Hors opérations non saisies', Icons.account_balance_wallet_outlined),
                ],
              );
            }),
            const SizedBox(height: 16),
            _panel('DERNIERS ENCAISSEMENTS', Column(children: [
              if (payments.isEmpty) const Text('Aucun paiement enregistré.', style: TextStyle(color: AppColors.muted, fontSize: 11)),
              for (final p in payments.take(30)) ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.payments_outlined, color: AppColors.green),
                title: Text('${p['amountMad']} MAD · ${p['method']}', style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
                subtitle: Text(p['note']?.toString() ?? p['bookingId']?.toString() ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
              ),
            ])),
            const SizedBox(height: 12),
            _panel('DERNIÈRES DÉPENSES', Column(children: [
              if (expenses.isEmpty) const Text('Aucune dépense enregistrée.', style: TextStyle(color: AppColors.muted, fontSize: 11)),
              for (final p in expenses.take(30)) ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined, color: AppColors.brass),
                title: Text('${p['amountMad']} MAD · ${p['category']}', style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
                subtitle: Text(p['note']?.toString() ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
              ),
            ])),
          ]);
        },
      ),
    ],
  );

  Future<void> _recordFinance(String type) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    final category = TextEditingController();
    String method = 'cash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: Text(type == 'payment' ? 'Enregistrer un paiement' : 'Ajouter une dépense'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Montant en MAD')),
          const SizedBox(height: 10),
          if (type == 'payment')
            DropdownButtonFormField<String>(
              initialValue: method,
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Espèces')),
                DropdownMenuItem(value: 'bank_transfer', child: Text('Virement bancaire')),
                DropdownMenuItem(value: 'card', child: Text('Carte')),
                DropdownMenuItem(value: 'other', child: Text('Autre')),
              ],
              onChanged: (v) { if (v != null) setDialog(() => method = v); },
              decoration: const InputDecoration(labelText: 'Mode de paiement'),
            )
          else
            TextField(controller: category, decoration: const InputDecoration(labelText: 'Catégorie')),
          const SizedBox(height: 10),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (facultatif)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      )),
    );
    final value = double.tryParse(amount.text.replaceAll(',', '.'));
    if (ok == true && value != null && value > 0) {
      try {
        await FirebaseFunctions.instanceFor(region: 'europe-west1')
            .httpsCallable(type == 'payment' ? 'recordPayment' : 'recordExpense')
            .call({
              'amountMad': value,
              if (type == 'payment') 'method': method,
              if (type == 'expense') 'category': category.text.trim().isEmpty ? 'Autre' : category.text.trim(),
              'note': note.text.trim(),
            });
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Opération non enregistrée : $e')));
      }
    }
    amount.dispose();
    note.dispose();
    category.dispose();
  }

  Widget _pricingSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pageIntro('Tarifs et catalogue', 'Gérez les tarifs journaliers en MAD. Le tarif minimum de lancement est de 200 MAD par jour.'),
      const SizedBox(height: 20),
      FutureBuilder<dynamic>(
        future: FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('listAdminModels').call(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
          if (snapshot.hasError) return _panel('TARIFS', const Text('Impossible de charger les tarifs. Initialisez les données de l’agence si nécessaire.', style: TextStyle(color: AppColors.muted)));
          final models = List<Map<String, dynamic>>.from((snapshot.data.data as Map)['models'].map((e) => Map<String, dynamic>.from(e as Map)));
          return _panel('TARIFS JOURNALIERS', Column(children: [
            for (final model in models)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.directions_car_outlined, color: AppColors.green),
                title: Text(model['name']?.toString() ?? model['id'].toString(), style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800)),
                subtitle: Text(model['isPublished'] == true ? 'Visible sur le site' : 'Masqué du site', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
                trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('${model['dailyRateMad'] ?? '—'} MAD / jour', style: const TextStyle(color: AppColors.forestDeep, fontSize: 12, fontWeight: FontWeight.w900)),
                  IconButton(onPressed: () => _editModelPrice(model), icon: const Icon(Icons.edit_outlined, color: AppColors.brass)),
                ]),
              ),
          ]));
        },
      ),
    ],
  );

  Future<void> _editModelPrice(Map<String, dynamic> model) async {
    final controller = TextEditingController(text: model['dailyRateMad']?.toString() ?? '200');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tarif · ${model['name']}'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Prix par jour (MAD)', helperText: 'Minimum autorisé : 200 MAD'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    final price = double.tryParse(controller.text.replaceAll(',', '.'));
    if (ok == true && price != null) {
      try {
        await FirebaseFunctions.instanceFor(region: 'europe-west1')
            .httpsCallable('updateModelPricing')
            .call({'modelId': model['id'], 'dailyRateMad': price});
        if (mounted) setState(() {});
      } on FirebaseFunctionsException catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Tarif invalide.')));
      }
    }
    controller.dispose();
  }

  Widget _overview() => FutureBuilder<Map<String, dynamic>>(
    future: _loadReservations(),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: Padding(padding: EdgeInsets.all(60), child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _pageIntro('Bienvenue dans votre agence.', 'Connectez Firebase, initialisez le parc et commencez à gérer les demandes.'),
            const SizedBox(height: 18),
            FilledButton.icon(onPressed: _initializeAgency, icon: const Icon(Icons.cloud_upload_outlined), label: const Text('Initialiser les modèles et les 9 véhicules')),
            const SizedBox(height: 18),
            _panel('CONFIGURATION REQUISE', const Text('Les données opérationnelles ne sont pas encore accessibles. Vérifiez que les fonctions Firebase sont déployées et que ce compte possède le rôle owner/admin.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6))),
          ],
        );
      }
      final bookings = snapshot.data!['bookings'] as List<Map<String, dynamic>>;
      final vehicles = snapshot.data!['vehicles'] as List<Map<String, dynamic>>;
      final pending = bookings.where((b) => b['status'] == 'pending_review').length;
      final active = bookings.where((b) => b['status'] == 'active').length;
      final confirmed = bookings.where((b) => b['status'] == 'confirmed').length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _pageIntro('Bonjour, bienvenue dans votre agence.', 'Voici votre activité en temps réel pour STE : AUTO LOCATION ANDALOUSS.'),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _initializeAgency,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Initialiser les modèles et les 9 véhicules'),
            ),
          ),
          const SizedBox(height: 22),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth > 1000 ? 4 : constraints.maxWidth > 620 ? 2 : 1;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: columns,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: columns == 1 ? 3.2 : 1.8,
              children: [
                _metric('Véhicules physiques', '${vehicles.length}', 'Immatriculations enregistrées', Icons.directions_car_outlined),
                _metric('Demandes à traiter', '$pending', 'En attente de validation', Icons.inbox_outlined),
                _metric('Locations en cours', '$active', 'Véhicules actuellement loués', Icons.key_outlined),
                _metric('Réservations à venir', '$confirmed', 'Confirmées avec véhicule attribué', Icons.event_available_outlined),
              ],
            );
          }),
          const SizedBox(height: 22),
          LayoutBuilder(builder: (context, constraints) {
            final narrow = constraints.maxWidth < 850;
            final fleet = _panel('ÉTAT DU PARC', Column(children: [
              for (final vehicle in vehicles.take(6)) _vehicleDocumentLine(vehicle),
              Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => setState(() => _section = 2), child: const Text('Gérer toute la flotte'))),
            ]));
            final recent = _panel('DEMANDES RÉCENTES', Column(children: [
              if (bookings.isEmpty) const Text('Aucune demande reçue pour le moment.', style: TextStyle(color: AppColors.muted, fontSize: 11)),
              for (final booking in bookings.take(4))
                Padding(padding: const EdgeInsets.only(bottom: 10), child: _bookingCard(booking, vehicles)),
              Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => setState(() => _section = 1), child: const Text('Voir les réservations'))),
            ]));
            return Flex(
              direction: narrow ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (narrow) fleet else Expanded(child: fleet),
                SizedBox(width: narrow ? 0 : 16, height: narrow ? 16 : 0),
                if (narrow) recent else Expanded(child: recent),
              ],
            );
          }),
        ],
      );
    },
  );

  Future<void> _initializeAgency() async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('initializeAgencyData')
          .call();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Les cinq modèles et les neuf véhicules ont été initialisés.')));
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Initialisation impossible.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Une erreur est survenue pendant l’initialisation.')));
    }
  }

  Widget _pageIntro(String title, String subtitle) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(color: AppColors.ink, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.6)), const SizedBox(height: 7), Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6))]);
  Widget _metric(String title, String value, String note, IconData icon) => Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Row(children: [Expanded(child: Text(title, style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700))), Icon(icon, color: AppColors.green, size: 19)]), Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 27, fontWeight: FontWeight.w900)), Text(note, style: const TextStyle(color: AppColors.muted, fontSize: 10))]));
  Widget _fleetPreview() => _panel('ÉTAT DU PARC', Column(children: [for (final v in initialVehicles.take(5)) _vehicleLine(v), Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => setState(() => _section = 2), child: const Text('Voir toute la flotte')))]));
  Widget _operationsPreview() => _panel('À CONFIGURER', Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
    _SetupLine(Icons.verified_user_outlined, 'Authentification administrateur', 'Firebase Auth + rôle admin'),
    _SetupLine(Icons.cloud_outlined, 'Base de données', 'Firestore et règles de sécurité'),
    _SetupLine(Icons.photo_camera_outlined, 'Dossiers véhicules', 'Photos, état et kilométrage'),
    _SetupLine(Icons.picture_as_pdf_outlined, 'Contrats PDF', 'Génération après validation'),
  ]));

  Widget _fleetSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pageIntro('Parc automobile', 'Gérez les neuf véhicules physiques, leurs immatriculations, leur kilométrage et leur état opérationnel.'),
      const SizedBox(height: 20),
      FutureBuilder<Map<String, dynamic>>(
        future: _loadReservations(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
          if (snapshot.hasError) return _panel('PARC AUTOMOBILE', const Text('Impossible de charger les véhicules. Lancez l’initialisation du parc depuis Firebase.', style: TextStyle(color: AppColors.muted)));
          final vehicles = snapshot.data!['vehicles'] as List<Map<String, dynamic>>;
          return _panel('VÉHICULES ET IMMATRICULATIONS · ${vehicles.length}', Column(
            children: [
              for (final vehicle in vehicles) _vehicleDocumentLine(vehicle),
            ],
          ));
        },
      ),
      const SizedBox(height: 14),
      const Text('Les réservations confirmées et les périodes de maintenance sont vérifiées côté serveur avant toute attribution.', style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.6)),
    ],
  );

  Widget _vehicleDocumentLine(Map<String, dynamic> vehicle) {
    final matchingModels = initialCarModels.where((m) => m.id == vehicle['modelId']).toList();
    final model = matchingModels.isEmpty ? null : matchingModels.first;
    final status = vehicle['status']?.toString() ?? 'available';
    final statusLabel = switch (status) {
      'available' => 'Disponible',
      'maintenance' => 'Maintenance',
      'unavailable' => 'Indisponible',
      _ => status,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(11)), child: const Icon(Icons.directions_car_outlined, color: AppColors.green)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(model?.name ?? vehicle['modelId'].toString(), style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w900)),
            Text('${vehicle['registrationNumber']} · ${vehicle['currentMileage'] ?? 'Km non renseigné'} km', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
          ])),
          SizedBox(
            width: 145,
            child: DropdownButtonFormField<String>(
              initialValue: ['available', 'maintenance', 'unavailable'].contains(status) ? status : 'available',
              isDense: true,
              decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 9, vertical: 7)),
              items: const [
                DropdownMenuItem(value: 'available', child: Text('Disponible')),
                DropdownMenuItem(value: 'maintenance', child: Text('Maintenance')),
                DropdownMenuItem(value: 'unavailable', child: Text('Indisponible')),
              ],
              onChanged: (value) {
                if (value != null && value != status) _updateVehicleStatus(vehicle, value);
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _updateVehicleStatus(Map<String, dynamic> vehicle, String status) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('upsertVehicle')
          .call({
            'registrationNumber': vehicle['registrationNumber'],
            'modelId': vehicle['modelId'],
            'status': status,
            'currentMileage': vehicle['currentMileage'],
          });
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('État du véhicule mis à jour.')));
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Mise à jour impossible.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Une erreur est survenue.')));
    }
  }

  Widget _vehicleLine(Vehicle vehicle) {
    final matches = initialCarModels.where((m) => m.id == vehicle.modelId);
    final model = matches.isEmpty ? null : matches.first;
    final status = switch (vehicle.status) { VehicleStatus.available => 'Disponible', VehicleStatus.reserved => 'Réservé', VehicleStatus.rented => 'En location', VehicleStatus.maintenance => 'Maintenance', VehicleStatus.unavailable => 'Indisponible', _ => 'À configurer' };
    return Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Row(children: [
      Container(width: 38, height: 38, decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.directions_car_outlined, color: AppColors.green, size: 19)),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(model?.name ?? vehicle.modelId, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)), Text(vehicle.registrationNumber, style: const TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: .6))])),
      Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6), decoration: BoxDecoration(color: const Color(0xFFF3F0E8), borderRadius: BorderRadius.circular(30)), child: Text(status, style: const TextStyle(color: AppColors.muted, fontSize: 9, fontWeight: FontWeight.w800))),
    ]));
  }

  Widget _panel(String title, Widget child) => Container(width: double.infinity, padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w900)), const SizedBox(height: 12), child]));
  Widget _placeholderSection(String title, String description, IconData icon) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _pageIntro(title, description), const SizedBox(height: 22),
    Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 54), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)), child: Column(children: [Icon(icon, color: AppColors.green, size: 42), const SizedBox(height: 15), const Text('Module prêt pour intégration', style: TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.w900)), const SizedBox(height: 8), const Text('Cette section est une interface de travail. Les données et les actions ne sont pas encore reliées au backend.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6))])),
  ]);
}

class _SetupLine extends StatelessWidget {
  const _SetupLine(this.icon, this.title, this.subtitle);
  final IconData icon; final String title; final String subtitle;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Row(children: [Icon(icon, color: AppColors.green, size: 18), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w800)), Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 10))]))]));
}
