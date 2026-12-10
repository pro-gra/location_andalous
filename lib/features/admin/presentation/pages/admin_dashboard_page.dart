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
  final _sections = const ['Vue générale', 'Réservations', 'Parc automobile', 'Calendrier flotte', 'Clients', 'Maintenance', 'Finances', 'Paramètres'];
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
      case 3: return _placeholderSection('Planning du parc', 'Vue calendrier / Gantt par véhicule : réservations confirmées, périodes de location et immobilisations de maintenance.', Icons.calendar_month_outlined);
      case 4: return _placeholderSection('Fichier clients', 'Historique des locations, coordonnées, documents et notes internes — accessible uniquement aux rôles autorisés.', Icons.people_outline);
      case 5: return _placeholderSection('Maintenance et incidents', 'Suivi des entretiens, pannes, dommages, immobilisations et prochaines échéances.', Icons.build_outlined);
      case 6: return _placeholderSection('Finances', 'Suivi des paiements, cautions, remboursements, dépenses et rentabilité par véhicule.', Icons.payments_outlined);
      case 7: return _placeholderSection('Paramètres de l’agence', 'Configuration des tarifs, saisons, conditions de location, utilisateurs et permissions.', Icons.settings_outlined);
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

  Widget _overview() {
    final vehicleCount = initialVehicles.length;
    final modelCount = initialCarModels.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _pageIntro('Bonjour, bienvenue dans votre agence.', 'Voici la structure de pilotage de votre activité de location B2C. Les indicateurs opérationnels apparaîtront après connexion Firebase.'),
      const SizedBox(height: 22),
      LayoutBuilder(builder: (context, c) {
        final columns = c.maxWidth > 1000 ? 4 : c.maxWidth > 620 ? 2 : 1;
        return GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: columns, crossAxisSpacing: 14, mainAxisSpacing: 14, childAspectRatio: columns == 1 ? 3.2 : 1.8, children: [
          _metric('Véhicules enregistrés', '$vehicleCount', 'Dans la flotte initiale', Icons.directions_car_outlined),
          _metric('Modèles publics', '$modelCount', 'Catalogue client', Icons.category_outlined),
          _metric('Demandes à traiter', '—', 'Données non connectées', Icons.inbox_outlined),
          _metric('Locations en cours', '—', 'Données non connectées', Icons.key_outlined),
        ]);
      }),
      const SizedBox(height: 22),
      LayoutBuilder(builder: (context, c) {
        final narrow = c.maxWidth < 850;
        final fleet = _fleetPreview();
        final tasks = _operationsPreview();
        return Flex(direction: narrow ? Axis.vertical : Axis.horizontal, crossAxisAlignment: CrossAxisAlignment.start, children: [if (narrow) fleet else Expanded(child: fleet), SizedBox(width: narrow ? 0 : 16, height: narrow ? 16 : 0), if (narrow) tasks else Expanded(child: tasks)]);
      }),
    ]);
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

  Widget _fleetSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _pageIntro('Parc automobile', 'Les 9 véhicules physiques connus de la configuration initiale. Les statuts réels doivent être alimentés depuis Firestore.'),
    const SizedBox(height: 20),
    _panel('VÉHICULES ET IMMATRICULATIONS', Column(children: [
      for (final v in initialVehicles) _vehicleLine(v),
    ])),
    const SizedBox(height: 14),
    const Text('Important : aucun véhicule n’est marqué disponible par défaut. La disponibilité devra être calculée depuis les réservations confirmées et les blocages de maintenance.', style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.6)),
  ]);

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
