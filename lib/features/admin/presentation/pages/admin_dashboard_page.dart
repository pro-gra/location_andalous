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
      const SizedBox(width: 12),
      const CircleAvatar(radius: 17, backgroundColor: AppColors.paleGreen, child: Icon(Icons.person_outline, color: AppColors.green, size: 18)),
    ]),
  );

  Widget _content() => SingleChildScrollView(padding: const EdgeInsets.all(24), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1320), child: _sectionBody())));

  Widget _sectionBody() {
    switch (_section) {
      case 1: return _placeholderSection('Demandes et réservations', 'Les demandes clients, leur validation, le refus et l’attribution de plaque seront affichés ici dès que Firestore sera connecté.', Icons.event_note_outlined);
      case 2: return _fleetSection();
      case 3: return _placeholderSection('Planning du parc', 'Vue calendrier / Gantt par véhicule : réservations confirmées, périodes de location et immobilisations de maintenance.', Icons.calendar_month_outlined);
      case 4: return _placeholderSection('Fichier clients', 'Historique des locations, coordonnées, documents et notes internes — accessible uniquement aux rôles autorisés.', Icons.people_outline);
      case 5: return _placeholderSection('Maintenance et incidents', 'Suivi des entretiens, pannes, dommages, immobilisations et prochaines échéances.', Icons.build_outlined);
      case 6: return _placeholderSection('Finances', 'Suivi des paiements, cautions, remboursements, dépenses et rentabilité par véhicule.', Icons.payments_outlined);
      case 7: return _placeholderSection('Paramètres de l’agence', 'Configuration des tarifs, saisons, conditions de location, utilisateurs et permissions.', Icons.settings_outlined);
      default: return _overview();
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
    _setupLine(Icons.cloud_outlined, 'Base de données', 'Firestore et règles de sécurité'),
    _setupLine(Icons.photo_camera_outlined, 'Dossiers véhicules', 'Photos, état et kilométrage'),
    _setupLine(Icons.picture_as_pdf_outlined, 'Contrats PDF', 'Génération après validation'),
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
