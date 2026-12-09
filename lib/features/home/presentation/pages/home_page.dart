import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../fleet/data/initial_fleet.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _fleetKey = GlobalKey();
  final _bookingKey = GlobalKey();
  final _footerKey = GlobalKey();
  DateTime _focusedDay = DateTime.now();
  DateTime? _rangeStart;
  DateTime? _rangeEnd;

  String _dateLabel(DateTime? date) {
    if (date == null) return 'Choisir une date';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  void _findCar() {
    if (_rangeStart == null || _rangeEnd == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner vos dates de départ et de retour.')),
      );
      return;
    }
    if (!_rangeEnd!.isAfter(_rangeStart!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La date de retour doit être après la date de départ.')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Bonne nouvelle : tous nos modèles sont disponibles pour le moment.')),
    );
    final target = _fleetKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final models = initialCarModels.where((model) => model.isVisible).toList();

    return Scaffold(
      body: SelectionArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _buildNavigation(context)),
            SliverToBoxAdapter(child: _buildHeroAndCalendar(context)),
            SliverToBoxAdapter(child: _buildFleet(context, models)),
            SliverToBoxAdapter(child: _buildTrustSection(context)),
            SliverToBoxAdapter(child: _buildFooter(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigation(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return Container(
          color: AppColors.canvas,
          padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 6, vertical: 14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1220),
              child: Row(
                children: [
                  const _BrandMark(),
                  const Spacer(),
                  if (!compact) ...[
                    _NavLink(label: 'Accueil', onTap: () {}),
                    _NavLink(label: 'Nos voitures', onTap: () => _scrollToFleet()),
                    _NavLink(label: 'Contact', onTap: () => _scrollToFooter()),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _scrollToBooking,
                      icon: const Icon(Icons.search_rounded, size: 17),
                      label: const Text('Trouver une voiture'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.ink,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                        shape: const StadiumBorder(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/my-bookings'),
                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                      label: const Text('Mes réservations'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ] else
                    PopupMenuButton<String>(
                      tooltip: 'Menu',
                      icon: const Icon(Icons.menu_rounded, color: AppColors.ink),
                      onSelected: (value) {
                        if (value == 'bookings') context.go('/my-bookings');
                        if (value == 'fleet') _scrollToFleet();
                        if (value == 'find') _scrollToBooking();
                        if (value == 'contact') _scrollToFooter();
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'find', child: Text('Trouver une voiture')),
                        PopupMenuItem(value: 'fleet', child: Text('Nos voitures')),
                        PopupMenuItem(value: 'bookings', child: Text('Mes réservations')),
                        PopupMenuItem(value: 'contact', child: Text('Contact')),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroAndCalendar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final compact = constraints.maxWidth < 700;
        return Container(
          decoration: const BoxDecoration(
            image: DecorationImage(
              image: NetworkImage(
                'https://images.pexels.com/photos/31574894/pexels-photo-31574894/free-photo-of-luxury-suv-on-scenic-mountain-road-at-sunset.jpeg?auto=compress&dpr=1&h=750&w=1260',
              ),
              fit: BoxFit.cover,
              alignment: Alignment.center,
            ),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xE6000000), Color(0xA6000000), Color(0x50000000)],
            ),
          ),
          padding: EdgeInsets.fromLTRB(compact ? 18 : 28, 48, compact ? 18 : 28, 48),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1220),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 10, child: _buildHeroCopy()),
                        const SizedBox(width: 38),
                        Expanded(flex: 9, child: _buildBookingPanel()),
                      ],
                    )
                  else ...[
                    _buildHeroCopy(),
                    const SizedBox(height: 28),
                    _buildBookingPanel(),
                  ],
                  const SizedBox(height: 28),
                  const Row(
                    children: [
                      Icon(Icons.verified_rounded, color: AppColors.goldLight, size: 18),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Une location simple, transparente et sans stress',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroCopy() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF0E7D5),
            borderRadius: BorderRadius.circular(30),
          ),
          child: const Text(
            'AUTO LOCATION ANDALOUSS',
            style: TextStyle(color: AppColors.ink, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'La route vous\nappartient.',
          style: TextStyle(fontSize: 48, height: 1.06, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -1.8),
        ),
        const SizedBox(height: 18),
        const Text(
          'Trouvez la voiture idéale pour vos déplacements. Choisissez vos dates et découvrez notre sélection de véhicules.',
          style: TextStyle(fontSize: 16, height: 1.65, color: Colors.white.withValues(alpha: 0.88)),
        ),
        const SizedBox(height: 26),
        Wrap(
          spacing: 22,
          runSpacing: 12,
          children: const [
            _MiniBenefit(icon: Icons.check_circle_outline, label: 'Réservation facile'),
            _MiniBenefit(icon: Icons.support_agent, label: 'Équipe à votre écoute'),
          ],
        ),
      ],
    );
  }

  Widget _buildBookingPanel() {
    return Container(
      key: _bookingKey,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: const [BoxShadow(color: Color(0x10000000), blurRadius: 30, offset: Offset(0, 12))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Trouvez une voiture', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(color: const Color(0xFFEAF4EC), borderRadius: BorderRadius.circular(30)),
                child: const Row(
                  children: [
                    Icon(Icons.circle, color: Color(0xFF3D9658), size: 8),
                    SizedBox(width: 6),
                    Text('Disponible', style: TextStyle(fontSize: 11, color: Color(0xFF367B4A), fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text('Sélectionnez votre période de location', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _DateBox(label: 'DÉPART', value: _dateLabel(_rangeStart), icon: Icons.calendar_today_outlined)),
              const SizedBox(width: 10),
              Expanded(child: _DateBox(label: 'RETOUR', value: _dateLabel(_rangeEnd), icon: Icons.event_available_outlined)),
            ],
          ),
          const SizedBox(height: 14),
          TableCalendar(
            firstDay: DateTime.now().subtract(const Duration(days: 1)),
            lastDay: DateTime.now().add(const Duration(days: 730)),
            focusedDay: _focusedDay,
            calendarFormat: CalendarFormat.month,
            rowHeight: 34,
            daysOfWeekHeight: 24,
            sixWeekMonthsEnforced: false,
            startingDayOfWeek: StartingDayOfWeek.monday,
            rangeSelectionMode: RangeSelectionMode.toggledOn,
            rangeStartDay: _rangeStart,
            rangeEndDay: _rangeEnd,
            availableCalendarFormats: const {CalendarFormat.month: 'Mois'},
            headerStyle: const HeaderStyle(
              titleCentered: true,
              formatButtonVisible: false,
              leftChevronIcon: Icon(Icons.chevron_left_rounded, color: AppColors.ink),
              rightChevronIcon: Icon(Icons.chevron_right_rounded, color: AppColors.ink),
              titleTextStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink),
              headerPadding: EdgeInsets.symmetric(vertical: 4),
            ),
            daysOfWeekStyle: const DaysOfWeekStyle(
              weekdayStyle: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700, fontSize: 11),
              weekendStyle: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700, fontSize: 11),
            ),
            calendarStyle: CalendarStyle(
              outsideDaysVisible: false,
              defaultTextStyle: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w500),
              weekendTextStyle: const TextStyle(color: AppColors.ink),
              todayDecoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.gold, width: 1.5),
              ),
              todayTextStyle: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800),
              selectedDecoration: const BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
              rangeStartDecoration: const BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
              rangeEndDecoration: const BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
              withinRangeDecoration: const BoxDecoration(color: Color(0xFFF3EBD9), shape: BoxShape.circle),
              rangeHighlightColor: const Color(0xFFF3EBD9),
              selectedTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              rangeStartTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              rangeEndTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            ),
            onRangeSelected: (start, end, focusedDay) {
              setState(() {
                _rangeStart = start;
                _rangeEnd = end;
                _focusedDay = focusedDay;
              });
            },
            onPageChanged: (focusedDay) => _focusedDay = focusedDay,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _findCar,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.ink,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Trouvez une voiture'),
                  SizedBox(width: 10),
                  Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFleet(BuildContext context, List models) {
    return Container(
      key: _fleetKey,
      color: AppColors.surface,
      padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 700 ? 20 : 28, vertical: 58),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('NOTRE SÉLECTION', style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              const Text('Nos voitures', style: TextStyle(color: AppColors.ink, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
              const SizedBox(height: 8),
              const Text('Des modèles sélectionnés pour accompagner tous vos trajets.', style: TextStyle(color: AppColors.muted, fontSize: 14)),
              const SizedBox(height: 28),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1000 ? 3 : constraints.maxWidth >= 620 ? 2 : 1;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: models.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                      mainAxisExtent: 270,
                    ),
                    itemBuilder: (context, index) {
                      final model = models[index];
                      return _CarCard(
                        name: model.name,
                        onTap: () => context.go('/car/${model.id}'),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrustSection(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Container(
      color: const Color(0xFFF4F0E8),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 28, vertical: 54),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('VOTRE TRANQUILLITÉ, NOTRE PRIORITÉ', style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: 1.8, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              const Text('Louez en toute confiance.', style: TextStyle(color: AppColors.ink, fontSize: 29, fontWeight: FontWeight.w800)),
              const SizedBox(height: 25),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900 ? 3 : constraints.maxWidth >= 580 ? 2 : 1;
                  return GridView.count(
                    crossAxisCount: columns,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: columns == 1 ? 3.3 : 1.65,
                    children: const [
                      _TrustCard(icon: Icons.verified_user_outlined, title: 'Confiance & transparence', body: 'Des informations claires à chaque étape de votre location.'),
                      _TrustCard(icon: Icons.support_agent_rounded, title: 'À votre écoute', body: 'Une équipe disponible pour vous accompagner.'),
                      _TrustCard(icon: Icons.directions_car_filled_outlined, title: 'Des véhicules suivis', body: 'Une flotte préparée pour prendre la route sereinement.'),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Container(
      key: _footerKey,
      color: AppColors.ink,
      padding: EdgeInsets.fromLTRB(MediaQuery.sizeOf(context).width < 700 ? 20 : 28, 42, MediaQuery.sizeOf(context).width < 700 ? 20 : 28, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 650;
                  final brand = const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ANDALOUSS', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2)),
                      SizedBox(height: 10),
                      SizedBox(width: 290, child: Text('Votre partenaire pour des déplacements simples et confortables.', style: TextStyle(color: Colors.white70, height: 1.5))),
                    ],
                  );
                  final contact = const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('CONTACT & AGENCE', style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
                      SizedBox(height: 12),
                      _FooterLine(icon: Icons.location_on_outlined, text: 'Adresse de l’agence'),
                      SizedBox(height: 9),
                      _FooterLine(icon: Icons.phone_outlined, text: 'Téléphone de contact'),
                      SizedBox(height: 9),
                      _FooterLine(icon: Icons.access_time, text: 'Horaires d’ouverture'),
                    ],
                  );
                  if (compact) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [brand, const SizedBox(height: 30), contact]);
                  }
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [brand, contact]);
                },
              ),
              const SizedBox(height: 34),
              const Divider(color: Color(0x33FFFFFF)),
              const SizedBox(height: 16),
              const Text('© AUTO LOCATION ANDALOUSS — Tous droits réservés.', style: TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }

  void _scrollToBooking() {
    final target = _bookingKey.currentContext;
    if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
  }

  void _scrollToFleet() {
    final target = _fleetKey.currentContext;
    if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 450));
  }

  void _scrollToFooter() {
    final target = _footerKey.currentContext;
    if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 450));
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Image.asset(
          'assets/images/logo/logo.png',
          width: 54,
          height: 54,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.directions_car_filled_rounded, color: AppColors.gold, size: 23),
          ),
        ),
        const SizedBox(width: 11),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ANDALOUSS', style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
            Text('AUTO LOCATION', style: TextStyle(color: AppColors.muted, fontSize: 9, letterSpacing: 1.8, fontWeight: FontWeight.w700)),
          ],
        ),
      ],
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(foregroundColor: AppColors.ink, padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14)),
    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
  );
}

class _MiniBenefit extends StatelessWidget {
  const _MiniBenefit({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: AppColors.gold, size: 18),
      const SizedBox(width: 7),
      Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
    ],
  );
}

class _DateBox extends StatelessWidget {
  const _DateBox({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(13), border: Border.all(color: AppColors.border)),
    child: Row(
      children: [
        Icon(icon, color: AppColors.gold, size: 18),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ],
    ),
  );
}

class _CarCard extends StatelessWidget {
  const _CarCard({required this.name, required this.onTap});
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border)),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFFEAF4EC), borderRadius: BorderRadius.circular(30)),
                  child: const Text('DISPONIBLE', style: TextStyle(color: Color(0xFF367B4A), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
                ),
                const Spacer(),
                const Icon(Icons.arrow_outward_rounded, color: AppColors.muted, size: 18),
              ],
            ),
            Expanded(
              child: Center(
                child: Container(
                  width: double.infinity,
                  height: 130,
                  decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(15)),
                  child: const Icon(Icons.directions_car_filled_rounded, color: AppColors.gold, size: 76),
                ),
              ),
            ),
            Text(name, style: const TextStyle(color: AppColors.ink, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Row(
              children: [
                Text('Découvrir le modèle', style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                SizedBox(width: 6),
                Icon(Icons.arrow_forward_rounded, color: AppColors.gold, size: 15),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _TrustCard extends StatelessWidget {
  const _TrustCard({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: AppColors.gold, size: 27),
        const SizedBox(height: 13),
        Text(title, style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 7),
        Text(body, style: const TextStyle(color: AppColors.muted, height: 1.45, fontSize: 12)),
      ],
    ),
  );
}

class _FooterLine extends StatelessWidget {
  const _FooterLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: AppColors.gold, size: 17),
      const SizedBox(width: 9),
      Text(text, style: const TextStyle(color: Colors.white70, fontSize: 12)),
    ],
  );
}
