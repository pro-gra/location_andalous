import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../booking/presentation/pages/car_booking_page.dart' show CarBookingPage;
import '../../../booking/presentation/widgets/time_slot_field.dart';
import '../../../fleet/data/fleet_images.dart';
import '../../../fleet/presentation/widgets/car_photo.dart';
import '../../../fleet/data/initial_fleet.dart';
import '../../../fleet/domain/entities/car_model.dart';
import '../../../chat/presentation/widgets/chat_widget.dart';
import '../../../reviews/presentation/widgets/customer_reviews_section.dart';
import '../../../../shared/widgets/reveal.dart';
import '../../../../shared/widgets/car_shuttle.dart';

/// Hero photograph. Drop a large landscape JPG (ideally 3840x2160) at this
/// path; until it exists the hero falls back to a forest-green gradient.
const _heroAsset = 'assets/images/hero/hero.jpeg';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _fleetKey = GlobalKey();
  final _bookingKey = GlobalKey();
  final _footerKey = GlobalKey();
  DateTime _focusedDay = DateUtils.dateOnly(DateTime.now());
  DateTime get _calendarToday => DateUtils.dateOnly(DateTime.now());
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  // Free units per model for the searched dates (absent = unknown).
  Map<String, int> _stock = {};
  bool _checkingStock = false;
  bool _stockFailed = false;
  String _startTime = '10:00';
  final TextEditingController _flightNumberController = TextEditingController();
  bool _airportPickup = false;
  bool _flightLookupLoading = false;
  String? _airportArrivalTime;
  Map<String, dynamic>? _flightInfo;
  String _endTime = '10:00';
  String _language = 'FR';
  String _currency = 'MAD';
  bool _calendarExpanded = false;
  bool _hasSearched = false;
  Map<String, dynamic> _siteContent = const {};
  String _siteT(String key, String fr, String en, String ar) { final suffix = _language == 'FR' ? 'Fr' : _language == 'EN' ? 'En' : 'Ar'; final v = _siteContent['$key$suffix']; return v is String && v.trim().isNotEmpty ? v : _t(fr, en, ar); }
  String _siteValue(String key, String fallback) { final v = _siteContent[key]; return v is String && v.trim().isNotEmpty ? v : fallback; }

  String _t(String fr, String en, String ar) => switch (_language) {
    'EN' => en,
    'AR' => ar,
    _ => fr,
  };

  String _dateLabel(DateTime? date) {
    if (date == null) return _t('Choisir une date', 'Choose a date', 'اختر تاريخاً');
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  void dispose() {
    _flightNumberController.dispose();
    super.dispose();
  }

  Future<void> _lookupFlightForSearch() async {
    final number = _flightNumberController.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (number.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Saisissez votre numéro de vol.', 'Enter your flight number.', 'أدخل رقم الرحلة.'))),
      );
      return;
    }
    setState(() {
      _flightLookupLoading = true;
      _flightInfo = null;
      _airportArrivalTime = null;
      _rangeStart = null;
      _rangeEnd = null;
      _hasSearched = false;
    });
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('lookupAirportFlight')
          .call({'flightNumber': number});
      final data = Map<String, dynamic>.from(result.data as Map);
      final arrivalTime = data['arrivalLocalTime']?.toString();
      final arrivalDateCandidates = <String?>[
        data['arrivalDate']?.toString(),
        data['scheduledArrival']?.toString().split('T').first,
        (data['arrival'] is Map
            ? ((data['arrival'] as Map)['date'] is Map
                ? (((data['arrival'] as Map)['date'] as Map)['local']?.toString())
                : ((data['arrival'] as Map)['date']?.toString()))
            : null),
      ];
      DateTime? arrivalDate;
      for (final candidate in arrivalDateCandidates) {
        arrivalDate = CarBookingPage.parseDate(candidate);
        if (arrivalDate != null) break;
      }
      if (data['found'] != true ||
          arrivalDate == null ||
          arrivalTime == null ||
          !RegExp(r'^\d{2}:\d{2}$').hasMatch(arrivalTime)) {
        throw StateError(data['message']?.toString() ?? 'Flight arrival date/time unavailable.');
      }
      if (!mounted) return;
      setState(() {
        _flightInfo = data;
        _airportArrivalTime = arrivalTime;
        _startTime = arrivalTime;
        _rangeStart = arrivalDate;
        _rangeEnd = null;
        _focusedDay = arrivalDate.add(const Duration(days: 1));
        _calendarExpanded = true;
      });
      final arrivalLabel = _dateLabel(arrivalDate) + ' · ' + arrivalTime;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Vol vérifié : arrivée le ', 'Flight verified: arrival on ', 'تم التحقق من الرحلة: الوصول يوم ') + arrivalLabel)),
      );
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Flight lookup failed.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _flightLookupLoading = false);
    }
  }

  Future<void> _loadAvailability() async {
    final s = _rangeStart;
    final e = _rangeEnd;
    if (s == null || e == null) return;
    setState(() { _checkingStock = true; _stockFailed = false; _stock = {}; });
    try {
      final res = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('getModelAvailability')
          .call({'startDate': CarBookingPage.formatDate(s), 'endDate': CarBookingPage.formatDate(e), 'startTime': _startTime, 'endTime': _endTime, 'airportPickup': _airportPickup});
      final raw = (res.data as Map)['availability'] as Map;
      final next = <String, int>{};
      raw.forEach((key, value) {
        final m = value as Map;
        next[key.toString()] = (m['free'] as num?)?.toInt() ?? 0;
      });
      if (!mounted || s != _rangeStart || e != _rangeEnd) return;
      setState(() { _stock = next; _checkingStock = false; });
    } catch (_) {
      // Unknown: the server still refuses a sold-out car when the request is sent.
      if (mounted) setState(() { _checkingStock = false; _stockFailed = true; });
    }
  }

  void _findCar() {
    if ((_airportPickup && (_flightInfo == null || _rangeStart == null)) || _rangeEnd == null || (!_airportPickup && _rangeStart == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Vérifiez votre vol puis sélectionnez la date de retour.', 'Verify your flight, then select the return date.', 'يرجى اختيار تاريخ الاستلام والإرجاع.'))),
      );
      return;
    }
    if (!_rangeEnd!.isAfter(_rangeStart!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('La date de retour doit être après la date de départ.', 'The return date must be after the pick-up date.', 'يجب أن يكون تاريخ الإرجاع بعد تاريخ الاستلام.'))),
      );
      return;
    }
    if (_airportPickup && (_flightInfo == null || _airportArrivalTime == null)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Vérifiez votre numéro de vol avant de rechercher les voitures.', 'Verify your flight number before searching for cars.', 'تحقق من رقم رحلتك قبل البحث عن السيارات.'))));
      return;
    }
    setState(() => _hasSearched = true);
    _loadAvailability();
    // The results are only built on the next frame, so scroll after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _fleetKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final models = initialCarModels.where((model) => model.isVisible).toList();

    return Directionality(
      textDirection: _language == 'AR' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
      body: Stack(children: [
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: Firebase.apps.isEmpty
            ? const Stream<DocumentSnapshot<Map<String, dynamic>>>.empty()
            : FirebaseFirestore.instance.collection('siteContent').doc('home').snapshots(),
        builder: (context, contentSnapshot) {
          _siteContent = contentSnapshot.data?.data() ?? const {};
          return SelectionArea(
            child: CustomScrollView(
              slivers: [
            SliverToBoxAdapter(child: _buildNavigation(context)),
            SliverToBoxAdapter(child: _buildHeroAndCalendar(context)),
            if (_hasSearched)
              SliverToBoxAdapter(child: _buildFleetWithLiveRates(context, models)),
            if (_siteContent['showServices'] != false) SliverToBoxAdapter(child: Reveal(child: _buildServices(context))),
            if (_siteContent['showHowItWorks'] != false) SliverToBoxAdapter(child: Reveal(child: _buildHowItWorks(context))),
            if (_siteContent['showShowcase'] != false) SliverToBoxAdapter(child: Reveal(child: _buildMoroccoShowcase(context))),
            if (_siteContent['showDelivery'] != false) SliverToBoxAdapter(child: Reveal(child: _buildDeliveryCoverage(context))),
            if (_siteContent['showFaq'] != false) SliverToBoxAdapter(child: Reveal(child: _buildFaq(context))),
            if (_siteContent['showTrust'] != false) SliverToBoxAdapter(child: Reveal(child: _buildTrustSection(context))),
            SliverToBoxAdapter(child: const CustomerReviewsSection()),
            SliverToBoxAdapter(child: _buildFooter(context)),
              ],
            ),
          );
        },
      ),
      ChatWidget(english: _language == 'EN'),
      ]),
    ));
  }

  Widget _buildNavigation(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 1450;
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.cream,
            border: Border(bottom: BorderSide(color: AppColors.hairline)),
          ),
          padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: 10),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1500),
              child: Row(
                children: [
                  const _BrandMark(),
                  const Spacer(),
                  if (!compact) ...[
                    _NavLink(label: _t('Accueil', 'Home', 'الرئيسية'), onTap: () {}),
                    _NavLink(label: _t('Nos voitures', 'Our cars', 'سياراتنا'), onTap: () => _scrollToFleet()),
                    _NavLink(label: _t('Contact', 'Contact', 'اتصل بنا'), onTap: () => _scrollToFooter()),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _scrollToBooking,
                      icon: const Icon(Icons.search_rounded, size: 17),
                      label: Text(_t('Trouver une voiture', 'Find a car', 'ابحث عن سيارة')),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.ink,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                        shape: const StadiumBorder(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PreferenceMenu(
                      language: _language,
                      currency: _currency,
                      onLanguageChanged: (value) => setState(() => _language = value),
                      onCurrencyChanged: (value) => setState(() => _currency = value),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/my-bookings'),
                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                      label: Text(_t('Mes réservations', 'My bookings', 'حجوزاتي')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ] else
                    PopupMenuButton<String>(
                      tooltip: _t('Menu', 'Menu', 'القائمة'),
                      icon: const Icon(Icons.menu_rounded, color: AppColors.ink),
                      onSelected: (value) {
                        if (value == 'bookings') context.go('/my-bookings');
                        if (value == 'fleet') _scrollToFleet();
                        if (value == 'find') _scrollToBooking();
                        if (value == 'contact') _scrollToFooter();
                        if (value == 'lang') _showLanguageMenu();
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(value: 'find', child: Text(_t('Trouver une voiture', 'Find a car', 'ابحث عن سيارة'))),
                        PopupMenuItem(value: 'fleet', child: Text(_t('Nos voitures', 'Our cars', 'سياراتنا'))),
                        PopupMenuItem(value: 'bookings', child: Text(_t('Mes réservations', 'My bookings', 'حجوزاتي'))),
                        PopupMenuItem(value: 'contact', child: Text(_t('Contact', 'Contact', 'اتصل بنا'))),
                        PopupMenuItem(value: 'lang', child: Text(_t('Langue / Currency', 'Language / Currency', 'اللغة / العملة'))),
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
    final compact = MediaQuery.sizeOf(context).width < 760;
    return Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            _heroAsset,
            fit: BoxFit.cover,
            alignment: compact ? const Alignment(0.62, 0) : const Alignment(0.5, 0.25),
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) => const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.forest, AppColors.forestDeep, Color(0xFF101B18)],
                ),
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xE60B211C), Color(0xA60B211C), Color(0x6B0B211C)],
                stops: [0, 0.58, 1],
              ),
            ),
          ),
        ),
        _heroContent(compact),
      ],
    );
  }

  Widget _heroContent(bool compact) {
    final width = MediaQuery.sizeOf(context).width;
    final intro = Column(
      crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppColors.goldLight.withValues(alpha: .55)),
          ),
          child: Text(
            _t('LOCATION ANDALOUSS  ·  MOHAMMEDIA', 'LOCATION ANDALOUSS  ·  MOHAMMEDIA', 'لوكيشن أندلس  ·  المحمدية'),
            style: TextStyle(color: AppColors.goldLight, fontSize: 10, letterSpacing: tracking(context, 1.6), fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          _siteT('heroTitle', 'La liberté de\nprendre la route.', 'The freedom\nto hit the road.', 'حرية الانطلاق\nنحو الطريق.'),
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? (width < 390 ? 36 : 42) : 66,
            height: 1.02,
            letterSpacing: tracking(context, compact ? -1.2 : -2.8),
            fontWeight: FontWeight.w900,
            shadows: const [Shadow(color: Color(0x66000000), blurRadius: 22, offset: Offset(0, 5))],
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510),
          child: Text(
            _siteT('heroSubtitle', 'Votre prochaine escapade commence ici. Choisissez vos dates et trouvez la voiture idéale.', 'Your next getaway starts here. Choose your dates and find the right car.', 'رحلتك القادمة تبدأ من هنا. اختر تواريخك واعثر على السيارة المناسبة.'),
            textAlign: compact ? TextAlign.center : TextAlign.start,
            style: TextStyle(color: Colors.white.withValues(alpha: .9), fontSize: compact ? 14 : 17, height: 1.7, fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 25),
        Wrap(
          alignment: compact ? WrapAlignment.center : WrapAlignment.start,
          spacing: 18,
          runSpacing: 10,
          children: [
            _heroTrustItem(Icons.verified_user_outlined, _t('Réservation vérifiée', 'Verified booking', 'حجز موثوق')),
            _heroTrustItem(Icons.location_on_outlined, _t('Départ de Mohammedia', 'Based in Mohammedia', 'الانطلاق من المحمدية')),
          ],
        ),
      ],
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 0 : 720),
      child: Padding(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 34, compact ? 48 : 72, compact ? 16 : 34, compact ? 30 : 54),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: compact
                ? Column(children: [intro, const SizedBox(height: 30), _buildBookingPanel()])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 11, child: intro),
                      const SizedBox(width: 52),
                      Expanded(flex: 9, child: _buildBookingPanel()),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _heroTrustItem(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: AppColors.goldLight, size: 17),
      const SizedBox(width: 7),
      Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    ],
  );

  Widget _buildBookingPanel() {
    final compact = MediaQuery.sizeOf(context).width < 900;
    // Keep the calendar collapsed on every screen until the visitor chooses dates.
    final showCalendar = _calendarExpanded;
    return Container(
      key: _bookingKey,
      padding: EdgeInsets.all(compact ? 17 : 22),
      decoration: BoxDecoration(
        // Soft glass effect: let the hero photograph show through the booking panel.
        color: Colors.white.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white.withValues(alpha: .38)),
        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 42, offset: Offset(0, 18))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .34), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withValues(alpha: .42))),
              child: const Icon(Icons.event_available_rounded, color: AppColors.brassDeep, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_t('Planifiez votre location', 'Plan your rental', 'خطط لرحلتك'), style: const TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(_t('Trouvez les voitures disponibles', 'Find available cars', 'اعثر على السيارات المتاحة'), style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w500)),
            ])),
          ]),
          const SizedBox(height: 20),
          _BookingField(icon: Icons.location_on_outlined, label: _t('LIEU DE PRISE EN CHARGE', 'PICK-UP LOCATION', 'مكان الاستلام'), value: _airportPickup ? 'Aéroport Mohammed V' : 'Mohammedia', onTap: () {}),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final stacked = constraints.maxWidth < 420;
            final pickup = _BookingField(icon: Icons.calendar_month_outlined, label: _t('DÉPART', 'PICK-UP', 'الاستلام'), value: _airportPickup && _flightInfo != null ? '${_dateLabel(_rangeStart)} · $_airportArrivalTime' : _dateLabel(_rangeStart), onTap: _airportPickup ? () {} : () => setState(() => _calendarExpanded = !_calendarExpanded));
            final dropoff = _BookingField(icon: Icons.calendar_month_outlined, label: _t('RETOUR', 'RETURN', 'الإرجاع'), value: _dateLabel(_rangeEnd), onTap: () => setState(() => _calendarExpanded = !_calendarExpanded));
            if (stacked) return Column(children: [pickup, const SizedBox(height: 10), dropoff]);
            return Row(children: [Expanded(child: pickup), const SizedBox(width: 10), Expanded(child: dropoff)]);
          }),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .30), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white.withValues(alpha: .45))),
            child: Row(children: [
              const Icon(Icons.flight_takeoff_rounded, color: AppColors.forestDeep, size: 19),
              const SizedBox(width: 9),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_t('PRISE EN CHARGE À L’AÉROPORT', 'AIRPORT PICK-UP', 'الاستلام من المطار'), style: const TextStyle(color: AppColors.ink, fontSize: 10, fontWeight: FontWeight.w900)),
                Text(_t('Le vol définit automatiquement le départ', 'Flight automatically sets pick-up date and time', 'تحدد الرحلة تاريخ ووقت الاستلام تلقائياً'), style: const TextStyle(color: AppColors.muted, fontSize: 10)),
              ])),
              Switch(value: _airportPickup, activeThumbColor: AppColors.forest, onChanged: (v) => setState(() {
                _airportPickup = v;
                _flightInfo = null;
                _airportArrivalTime = null;
                _rangeStart = null;
                _rangeEnd = null;
                _calendarExpanded = false;
                _hasSearched = false;
                if (!v) _startTime = '10:00';
              })),
            ]),
          ),
          if (_airportPickup) ...[
            const SizedBox(height: 10),
            TextField(controller: _flightNumberController, textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {
                _flightInfo = null;
                _airportArrivalTime = null;
                _rangeStart = null;
                _rangeEnd = null;
                _hasSearched = false;
              }),
              decoration: InputDecoration(labelText: _t('Numéro de vol obligatoire', 'Flight number required', 'رقم الرحلة مطلوب'), hintText: 'Ex. AT 205', prefixIcon: const Icon(Icons.flight_outlined), filled: true, fillColor: Colors.white.withValues(alpha: .55))),
            const SizedBox(height: 8),
            if (_flightInfo == null)
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: _flightLookupLoading || _flightNumberController.text.trim().isEmpty ? null : _lookupFlightForSearch,
                icon: _flightLookupLoading ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.travel_explore_rounded, size: 17),
                label: Text(_t('Vérifier le vol', 'Verify flight', 'تحقق من الرحلة')),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.forestDeep, side: const BorderSide(color: AppColors.forest), minimumSize: const Size.fromHeight(43)))),
            if (_flightInfo != null) Padding(padding: const EdgeInsets.only(top: 8), child: Container(
              width: double.infinity, padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(11)),
              child: Text('${_flightInfo!['flightNumber']} · ${_flightInfo!['airline'] ?? ''} · ${_t('Arrivée le', 'Arrival on', 'الوصول يوم')} ${_dateLabel(_rangeStart)} · ${_airportArrivalTime ?? ''}', style: const TextStyle(color: AppColors.forestDeep, fontSize: 11, fontWeight: FontWeight.w800)))),
          ],
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final stacked = constraints.maxWidth < 420;
            final start = _airportPickup
                ? Container(height: 54, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .42), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: .55))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_t('ARRIVÉE DU VOL', 'FLIGHT ARRIVAL', 'وصول الرحلة'), style: const TextStyle(color: AppColors.muted, fontSize: 9, fontWeight: FontWeight.w800)),
                      Text(_airportArrivalTime == null ? '—' : '${_dateLabel(_rangeStart)} · $_airportArrivalTime', style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w900))]))
                : TimeSlotField(label: _t('HEURE DE DÉPART', 'PICK-UP TIME', 'ساعة الاستلام'), value: _startTime, onChanged: (v) => setState(() { _startTime = v; _hasSearched = false; }));
            final end = TimeSlotField(label: _t('HEURE DE RETOUR', 'RETURN TIME', 'ساعة الإرجاع'), slots: kReturnSlots, value: _endTime, onChanged: (v) => setState(() { _endTime = v; _hasSearched = false; }));
            if (stacked) return Column(children: [start, const SizedBox(height: 10), end]);
            return Row(children: [Expanded(child: start), const SizedBox(width: 10), Expanded(child: end)]);
          }),
          const SizedBox(height: 17),
          if (showCalendar) ...[
            Container(
              padding: EdgeInsets.all(compact ? 7 : 12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .28), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white.withValues(alpha: .42))),
              child: TableCalendar(
                firstDay: _airportPickup && _rangeStart != null ? DateUtils.dateOnly(_rangeStart!.add(const Duration(days: 1))) : _calendarToday,
                lastDay: _calendarToday.add(const Duration(days: 730)),
                focusedDay: (() {
                  final first = _airportPickup && _rangeStart != null
                      ? DateUtils.dateOnly(_rangeStart!.add(const Duration(days: 1)))
                      : _calendarToday;
                  final last = _calendarToday.add(const Duration(days: 730));
                  final focused = DateUtils.dateOnly(_focusedDay);
                  if (focused.isBefore(first)) return first;
                  if (focused.isAfter(last)) return last;
                  return focused;
                })(),
                calendarFormat: CalendarFormat.month,
                rowHeight: compact ? 37 : 39,
                daysOfWeekHeight: 25,
                sixWeekMonthsEnforced: false,
                startingDayOfWeek: StartingDayOfWeek.monday,
                rangeSelectionMode: _airportPickup ? RangeSelectionMode.toggledOff : RangeSelectionMode.toggledOn,
                rangeStartDay: _airportPickup ? null : _rangeStart,
                rangeEndDay: _airportPickup ? null : _rangeEnd,
                selectedDayPredicate: _airportPickup ? (day) => isSameDay(_rangeEnd, day) : null,
                enabledDayPredicate: _airportPickup ? (day) => _rangeStart != null && day.isAfter(_rangeStart!) : null,
                availableCalendarFormats: {CalendarFormat.month: _t('Mois', 'Month', 'الشهر')},
                headerStyle: HeaderStyle(
                  titleCentered: true,
                  formatButtonVisible: false,
                  leftChevronIcon: const Icon(Icons.chevron_left_rounded, color: AppColors.ink),
                  rightChevronIcon: const Icon(Icons.chevron_right_rounded, color: AppColors.ink),
                  titleTextStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.ink),
                  headerPadding: const EdgeInsets.symmetric(vertical: 5),
                  leftChevronMargin: const EdgeInsets.symmetric(horizontal: 4),
                  rightChevronMargin: const EdgeInsets.symmetric(horizontal: 4),
                ),
                daysOfWeekStyle: const DaysOfWeekStyle(
                  weekdayStyle: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 10),
                  weekendStyle: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 10),
                ),
                calendarStyle: CalendarStyle(
                  outsideDaysVisible: false,
                  defaultTextStyle: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w600),
                  weekendTextStyle: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w600),
                  todayDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.gold, width: 1.5)),
                  selectedDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                  rangeStartDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                  rangeEndDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                  withinRangeDecoration: const BoxDecoration(color: Color(0xFFEDE2CC), shape: BoxShape.circle),
                  rangeHighlightColor: const Color(0xFFEDE2CC),
                  selectedTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                  rangeStartTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                  rangeEndTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                ),
                onDaySelected: _airportPickup ? (selectedDay, focusedDay) => setState(() {
                  _rangeEnd = selectedDay;
                  _focusedDay = focusedDay;
                  _hasSearched = false;
                }) : null,
                onRangeSelected: _airportPickup ? null : (start, end, focusedDay) => setState(() {
                  _rangeStart = start;
                  _rangeEnd = end;
                  _focusedDay = focusedDay;
                  _hasSearched = false;
                }),
                onPageChanged: (focusedDay) => _focusedDay = focusedDay,
              ),
            ),
            const SizedBox(height: 15),
          ] else ...[
            OutlinedButton.icon(
              onPressed: () => setState(() => _calendarExpanded = true),
              icon: const Icon(Icons.calendar_month_rounded, size: 17),
              label: Text(_t('Ouvrir le calendrier', 'Open calendar', 'افتح التقويم')),
              style: OutlinedButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: .16), foregroundColor: AppColors.forestDeep, side: BorderSide(color: Colors.white.withValues(alpha: .58)), minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(width: double.infinity, child: _searchButton()),
          if (_calendarExpanded)
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => setState(() => _calendarExpanded = false),
                child: Text(_t('Masquer le calendrier', 'Hide calendar', 'إخفاء التقويم'), style: const TextStyle(color: AppColors.muted, fontSize: 11)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _searchButton() => FilledButton.icon(
    onPressed: _findCar,
    icon: const Icon(Icons.search_rounded, size: 18),
    label: Text(_t('Voir les voitures', 'Find cars', 'اعثر على سيارة')),
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.forestDeep.withValues(alpha: .70),
      foregroundColor: Colors.white,
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
    ),
  );

  Widget _buildMoroccoShowcase(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final stories = [
      (
        'https://images.unsplash.com/photo-1539020140153-e479b8c22e70?auto=format&fit=crop&w=1100&q=85',
        _t('VILLES & CULTURE', 'CITIES & CULTURE', 'المدن والثقافة'),
        _t('Des ruelles pleines de vie', 'Streets full of life', 'أزقة تنبض بالحياة'),
        _t('Prenez le temps de découvrir les médinas, les marchés et les adresses qui donnent au Maroc son caractère.', 'Take time to explore the medinas, markets and local places that give Morocco its character.', 'اكتشف المدن العتيقة والأسواق والأماكن التي تمنح المغرب طابعه الخاص.'),
      ),
      (
        'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1100&q=85',
        _t('GRANDS ESPACES', 'OPEN LANDSCAPES', 'الطبيعة الواسعة'),
        _t('La route est à vous', 'The road is yours', 'الطريق ينتظرك'),
        _t('Des paysages changeants, des haltes spontanées et la liberté de voyager à votre rythme.', 'Changing landscapes, spontaneous stops and the freedom to travel at your own pace.', 'مناظر متغيرة ومحطات عفوية وحرية السفر بإيقاعك الخاص.'),
      ),
      (
        'https://images.unsplash.com/photo-1518548419970-58e3b4079ab2?auto=format&fit=crop&w=1100&q=85',
        _t('ESCAPADES', 'GETAWAYS', 'رحلات قصيرة'),
        _t('Chaque trajet devient un souvenir', 'Make every drive a memory', 'اجعل كل رحلة ذكرى'),
        _t('Que ce soit pour un week-end ou un long séjour, partez confortablement depuis Mohammedia.', 'Whether it is a weekend away or a longer stay, set off comfortably from Mohammedia.', 'سواء لعطلة نهاية الأسبوع أو إقامة أطول، انطلق براحة من المحمدية.'),
      ),
    ];

    return Container(
      color: const Color(0xFFF7F5F0),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 58 : 78),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('INSPIREZ-VOUS', 'GET INSPIRED', 'استلهم رحلتك'), style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(
                _siteT('showcaseTitle', 'Le Maroc se découvre\naussi sur la route.', 'Discover more of Morocco\nalong the way.', 'اكتشف المزيد من المغرب\nعلى الطريق.'),
                style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 30 : 42, height: 1.08, fontWeight: FontWeight.w900, letterSpacing: -1.2),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: Text(
                  _siteT('showcaseSubtitle', 'Des escapades côtières aux villes historiques, trouvez l’inspiration pour votre prochain voyage.', 'From coastal escapes to historic cities, find inspiration for your next journey.', 'من الرحلات الساحلية إلى المدن التاريخية، استلهم وجهتك القادمة.'),
                  style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7),
                ),
              ),
              const SizedBox(height: 28),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900 ? 3 : constraints.maxWidth >= 600 ? 2 : 1;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: stories.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                      mainAxisExtent: compact ? 360 : 410,
                    ),
                    itemBuilder: (context, index) {
                      final story = stories[index];
                      return Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: const Color(0xFFE8E3DA)),
                          boxShadow: const [BoxShadow(color: Color(0x100F2B24), blurRadius: 24, offset: Offset(0, 10))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.network(
                                    story.$1,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(colors: [AppColors.forest, AppColors.forestDeep]),
                                      ),
                                      child: Center(child: Icon(Icons.landscape_outlined, color: AppColors.goldLight, size: 54)),
                                    ),
                                  ),
                                  Positioned(
                                    left: 14,
                                    top: 14,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(30)),
                                      child: Text(story.$2, style: const TextStyle(color: AppColors.forest, fontSize: 9, letterSpacing: 1, fontWeight: FontWeight.w900)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 5,
                              child: Padding(
                                padding: const EdgeInsets.all(19),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(story.$3, style: const TextStyle(color: AppColors.forestDeep, fontSize: 18, fontWeight: FontWeight.w900)),
                                    const SizedBox(height: 9),
                                    Expanded(child: Text(story.$4, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6))),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildServices(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Container(
      color: const Color(0xFFF6F4EF),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 60 : 84),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('NOS SERVICES', 'OUR SERVICES', 'خدماتنا'), style: TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Text(_siteT('servicesTitle', 'La location, en toute simplicité.', 'Car rental, made simple.', 'تأجير السيارات بكل سهولة.'), style: TextStyle(color: Color(0xFF172521), fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -1.1)),
              const SizedBox(height: 10),
              Text(_siteT('servicesSubtitle', 'Choisissez votre mode de livraison. Nous nous occupons du reste.', 'Choose your delivery option. We will take care of the rest.', 'اختر طريقة استلام السيارة، وسنتكفل بالباقي.'), style: TextStyle(color: Color(0xFF718079), fontSize: 14, height: 1.6)),
              const SizedBox(height: 28),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900 ? 3 : constraints.maxWidth >= 580 ? 2 : 1;
                return GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: columns == 1 ? 0.98 : 1.22,
                  children: [
                    _ServiceCard(imageUrl: 'https://images.unsplash.com/photo-1500375592092-40eb2168fd21?auto=format&fit=crop&w=1000&q=88', icon: Icons.local_shipping_outlined, tag: _t('GRATUIT', 'FREE', 'مجاني'), title: _t('Mohammedia', 'Mohammedia', 'المحمدية'), body: _t('Livraison gratuite à Mohammedia.', 'Free delivery in Mohammedia.', 'توصيل مجاني في المحمدية.'), accent: true),
                    _ServiceCard(imageUrl: 'https://images.unsplash.com/photo-1436491865332-7a61a109cc05?auto=format&fit=crop&w=1000&q=88', icon: Icons.flight_takeoff_rounded, tag: _t('SERVICE PAYANT', 'PAID SERVICE', 'خدمة مدفوعة'), title: _t('Transfert aéroport', 'Airport transfer', 'خدمة المطار'), body: _t('Prise en charge ou retour à l’aéroport Mohammed V, sur demande.', 'Pick-up or drop-off at Mohammed V Airport, on request.', 'استلام أو إرجاع السيارة في مطار محمد الخامس عند الطلب.'), accent: false),
                    _ServiceCard(imageUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1000&q=88', icon: Icons.location_on_outlined, tag: _t('HORS ZONE GRATUITE', 'OUTSIDE FREE ZONE', 'خارج نطاق التوصيل المجاني'), title: _t('Autres lieux sur demande', 'Other locations on request', 'مناطق أخرى عند الطلب'), body: _t('Pour les villes hors de notre zone de livraison gratuite, contactez-nous. Des frais peuvent s’appliquer selon la distance.', 'For locations outside our free delivery area, contact us. Additional fees may apply depending on distance.', 'للمناطق خارج نطاق التوصيل المجاني، يرجى التواصل معنا. قد تُطبق رسوم حسب المسافة.'), accent: false),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHowItWorks(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final steps = [
      (Icons.calendar_month_rounded, '01', _t('Choisissez vos dates', 'Choose your dates', 'اختر تواريخك'), _t('Indiquez vos dates de départ et de retour dans le calendrier.', 'Set your pick-up and return dates in the calendar.', 'حدد تاريخ الاستلام والإرجاع في التقويم.')),
      (Icons.directions_car_filled_rounded, '02', _t('Sélectionnez un modèle', 'Choose a model', 'اختر السيارة'), _t('Comparez nos modèles et consultez les détails de chaque voiture.', 'Explore our models and review each car’s details.', 'تصفح سياراتنا واطلع على تفاصيل كل سيارة.')),
      (Icons.verified_outlined, '03', _t('Confirmez votre demande', 'Confirm your request', 'أكد طلبك'), _t('Envoyez votre demande. La réservation est confirmée après validation par notre équipe.', 'Send your request. Your booking is confirmed after our team reviews it.', 'أرسل طلبك. يتم تأكيد الحجز بعد مراجعته من فريقنا.')),
    ];
    return Container(
      color: AppColors.cream,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 64 : 88),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('COMMENT ÇA MARCHE', 'HOW IT WORKS', 'كيف تتم العملية'), style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Text(_t('Votre location, en trois étapes.', 'Your rental in three simple steps.', 'استئجار سيارتك في ثلاث خطوات.'), style: TextStyle(color: AppColors.ink, fontSize: compact ? 27 : 34, fontWeight: FontWeight.w900, letterSpacing: -1.1)),
              const SizedBox(height: 12),
              Text(_t('Un parcours clair, de la recherche à la confirmation.', 'A clear journey, from your search to booking confirmation.', 'خطوات واضحة من البحث حتى تأكيد الحجز.'), style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.6)),
              const SizedBox(height: 30),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 850 ? 3 : constraints.maxWidth >= 560 ? 2 : 1;
                return GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: columns == 1 ? 1.48 : 1.22,
                  children: [
                    for (final step in steps)
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(color: const Color(0xFFFAF9F7), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFEAE6DF))),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Row(children: [
                            Container(width: 46, height: 46, decoration: BoxDecoration(color: const Color(0xFFF3EBDD), borderRadius: BorderRadius.circular(14)), child: Icon(step.$1, color: const Color(0xFFB58A4A), size: 22)),
                            const Spacer(),
                            Text(step.$2, style: const TextStyle(color: Color(0xFFC8C1B6), fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                          ]),
                          const SizedBox(height: 18),
                          Text(step.$3, style: const TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          Text(step.$4, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6)),
                        ]),
                      ),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDeliveryCoverage(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 820;
    final coverage = Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 24 : 34),
      decoration: BoxDecoration(
        color: const Color(0xFF173C35),
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF245B4B), Color(0xFF102B25)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.location_on_outlined, color: Color(0xFFB58A4A), size: 27),
        const SizedBox(height: 16),
        Text(_t('Livraison gratuite à Mohammedia', 'Free delivery in Mohammedia', 'توصيل مجاني في المحمدية'), style: const TextStyle(color: Colors.white, fontSize: 21, height: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Text(_t('Profitez de la livraison gratuite à', 'Enjoy free delivery in', 'استفد من التوصيل المجاني في'), style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13)),
        const SizedBox(height: 18),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final city in ['Mohammedia'])
            Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .09), borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.white24)), child: Text(city, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 22),
        const Divider(color: Colors.white24),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.flight_takeoff_rounded, color: Color(0xFFB58A4A), size: 20),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_t('Aéroport Mohammed V', 'Mohammed V Airport', 'مطار محمد الخامس'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(_t('Service de prise en charge et de retour payant, sur demande.', 'Paid pick-up and drop-off service available on request.', 'خدمة استلام وإرجاع مدفوعة عند الطلب.'), style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 12, height: 1.5)),
          ])),
        ]),
      ]),
    );
    final intro = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
      const Text('À VOTRE SERVICE', style: TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      Text(_t('La bonne voiture, au bon endroit.', 'The right car, where you need it.', 'السيارة المناسبة، في المكان المناسب.'), style: TextStyle(color: AppColors.ink, fontSize: compact ? 28 : 36, height: 1.12, fontWeight: FontWeight.w900, letterSpacing: -1.1)),
      const SizedBox(height: 14),
      Text(_t('Nous facilitons votre départ avec des options de livraison adaptées à votre destination.', 'We make getting on the road easier with delivery options suited to your destination.', 'نسهل انطلاقك بخيارات توصيل تناسب وجهتك.'), style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7)),
      const SizedBox(height: 18),
      Row(children: [
        const Icon(Icons.support_agent_rounded, color: Color(0xFFB58A4A), size: 20),
        const SizedBox(width: 9),
        Expanded(child: Text(_t('Un besoin particulier ? Contactez notre équipe.', 'Have a special request? Contact our team.', 'هل لديك طلب خاص؟ تواصل مع فريقنا.'), style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700))),
      ]),
    ]);
    return Container(
      color: const Color(0xFFF6F4EF),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: 68),
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1220),
        child: compact ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [intro, const SizedBox(height: 28), coverage]) : Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(child: intro), const SizedBox(width: 54), Expanded(child: coverage)]),
      )),
    );
  }

  void _showLanguageMenu() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_t('Langue et devise', 'Language and currency', 'اللغة والعملة'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: ['FR', 'EN', 'AR'].map((value) => ChoiceChip(label: Text(value), selected: _language == value, onSelected: (_) { setState(() => _language = value); Navigator.pop(context); })).toList()),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: ['MAD', 'EUR', 'USD'].map((value) => ChoiceChip(label: Text(value), selected: _currency == value, onSelected: (_) { setState(() => _currency = value); Navigator.pop(context); })).toList()),
          ]),
        ),
      ),
    );
  }

  Widget _buildFleetWithLiveRates(BuildContext context, List<CarModel> fallbackModels) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('carModels').snapshots(),
      builder: (context, snapshot) {
        // Offline, rules not deployed yet, or still loading: show the defaults.
        if (!snapshot.hasData) return _buildFleet(context, fallbackModels);
        final records = {for (final doc in snapshot.data!.docs) doc.id: doc.data()};
        final liveModels = <CarModel>[];
        for (final model in fallbackModels) {
          final r = records[model.id];
          if (r == null) {
            // Never edited in the admin: keep the default model.
            liveModels.add(model);
            continue;
          }
          // Only an explicit "hidden" removes a model from the site.
          if (r['isPublished'] == false) continue;
          String? text(String key) {
            final v = r[key];
            return v is String && v.trim().isNotEmpty ? v.trim() : null;
          }
          final rate = r['dailyRateMad'];
          final seats = r['seats'];
          final urls = r['imageUrls'];
          liveModels.add(CarModel(
            id: model.id,
            name: text('name') ?? model.name,
            dailyRateMad: rate is num ? rate.toDouble() : model.dailyRateMad,
            transmission: text('transmission') ?? model.transmission,
            fuel: text('fuel') ?? model.fuel,
            seats: seats is num ? seats.toInt() : model.seats,
            luggage: model.luggage,
            doors: model.doors,
            bootLiters: model.bootLiters,
            bodyType: model.bodyType,
            description: text('description') ?? model.description,
            imageUrls: urls is List
                ? urls.whereType<String>().where((u) => u.trim().isNotEmpty).toList()
                : model.imageUrls,
            isVisible: model.isVisible,
          ));
        }
        return _buildFleet(context, liveModels);
      },
    );
  }

  Widget _buildFleet(BuildContext context, List<CarModel> allModels) {
    // Show only the cars that are really free for these dates and hours.
    // If the check could not run, show everything (the server still refuses
    // a sold-out car when the request is sent).
    final models = (_checkingStock || _stockFailed)
        ? <CarModel>[]
        : allModels.where((m) => (_stock[m.id] ?? 0) > 0).toList();
    final freeCount = models.length;
    final compact = MediaQuery.sizeOf(context).width < 700;
    final start = _rangeStart;
    final end = _rangeEnd;
    final period = (start != null && end != null)
        ? _t('Du ${_dateLabel(start)} au ${_dateLabel(end)}', 'From ${_dateLabel(start)} to ${_dateLabel(end)}', 'من ${_dateLabel(start)} إلى ${_dateLabel(end)}')
        : '';
    return Container(
      key: _fleetKey,
      color: AppColors.cream,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 56 : 80),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(width: 28, height: 2, color: AppColors.brass),
                const SizedBox(width: 10),
                Text(_t('VOITURES DISPONIBLES', 'AVAILABLE CARS', 'السيارات المتوفرة'), style: TextStyle(color: AppColors.brassDeep, fontSize: 11, letterSpacing: tracking(context, 2.2), fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 14),
              Text(_t('Choisissez votre voiture', 'Choose your car', 'اختر سيارتك'), style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 28 : 40, height: 1.1, fontWeight: FontWeight.w900, letterSpacing: tracking(context, -1.2))),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (period.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.brassSoft, borderRadius: BorderRadius.circular(30)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.event_outlined, size: 15, color: AppColors.brassDeep),
                        const SizedBox(width: 6),
                        Text(period, style: const TextStyle(color: AppColors.brassDeep, fontSize: 12, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  if (!_checkingStock) Text(_stockFailed ? _t('Disponibilités non vérifiées (service indisponible). Réessayez ou contactez l’agence.', 'Availability could not be checked. Try again or contact the agency.', 'تعذر التحقق من التوفر. أعد المحاولة أو اتصل بالوكالة.') : _checkingStock ? _t('Vérification des disponibilités…', 'Checking availability…', 'جارٍ التحقق من التوفر…') : freeCount == 0 && _stock.isNotEmpty ? _t('Aucune voiture libre sur ces dates. Essayez d’autres dates.', 'No car is free on these dates. Try other dates.', 'لا توجد سيارة متوفرة في هذه التواريخ. جرّب تواريخ أخرى.') : _t('$freeCount modèle${freeCount > 1 ? 's' : ''} disponible${freeCount > 1 ? 's' : ''} sur ces dates. Touchez une voiture pour voir ses détails.', '$freeCount model${freeCount > 1 ? 's' : ''} available on these dates. Tap a car to see its details.', '$freeCount طرازات متوفرة في هذه التواريخ. اضغط على سيارة لعرض تفاصيلها.'), style: const TextStyle(color: AppColors.muted, fontSize: 14)),
                ],
              ),
              const SizedBox(height: 32),
              if (_checkingStock)
                Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: const CarShuttle()))
              else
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
                      mainAxisExtent: (constraints.maxWidth / columns * 0.82).clamp(390.0, 470.0).toDouble(),
                    ),
                    itemBuilder: (context, index) {
                      final model = models[index];
                      final imagePath = FleetImages.forModel(model.id) ?? '';
                      return _CarCard(
                        name: model.name,
                        imagePath: imagePath,
                        // Keep the Logan's original transparent product cut-out, like the other fleet cards.
                        imageUrl: model.id == 'dacia-logan' || model.imageUrls.isEmpty ? null : model.imageUrls.first,
                        fuel: model.fuel ?? _t('Selon véhicule', 'Vehicle dependent', 'حسب السيارة'),
                        transmission: model.transmission ?? _t('Selon véhicule', 'Vehicle dependent', 'حسب السيارة'),
                        luggage: model.luggage == null ? null : '${model.luggage} ${_t('valises', 'bags', 'حقائب')}',
                        seats: model.seats == null ? null : '${model.seats} ${_t('places', 'seats', 'مقاعد')}',
                        price: '${(model.dailyRateMad == null || model.dailyRateMad! < 200 ? 200 : model.dailyRateMad!).toStringAsFixed(0)} MAD',
                        perDay: _t('/ jour', '/ day', '/ يوم'),
                        reserveLabel: _t('Réservez', 'Reserve', 'احجز'),
                        soldOut: (_stock[model.id] ?? 1) < 1,
                        leftCount: _stock[model.id],
                        soldOutLabel: _t('Indisponible', 'Unavailable', 'غير متوفرة'),
                        onTap: () => _openCar(model.id),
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

  /// Opens the detail page, carrying the searched dates. `push` keeps the
  /// results (and the dates) here so the back button returns to them.
  void _openCar(String modelId) {
    final start = _rangeStart;
    final end = _rangeEnd;
    final params = <String, String>{};
    if (start != null && end != null) {
      params['start'] = CarBookingPage.formatDate(start);
      params['end'] = CarBookingPage.formatDate(end);
      params['st'] = _startTime;
      params['et'] = _endTime;
      if (_airportPickup && _flightInfo != null && _airportArrivalTime != null) {
        params['airport'] = '1';
        params['flight'] = _flightNumberController.text.trim().toUpperCase();
        params['arrival'] = _airportArrivalTime!;
        params['flightInfo'] = jsonEncode(_flightInfo);
      }
    }
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    context.push('/car/$modelId$query');
  }

  Widget _buildFaq(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final questions = [
      (_t('Comment réserver une voiture ?', 'How do I book a car?', 'كيف أحجز سيارة؟'), _t('Choisissez vos dates, consultez les modèles proposés puis envoyez votre demande de réservation. Notre équipe vous confirme la disponibilité et les détails.', 'Choose your dates, review the models shown, then send a booking request. Our team will confirm availability and the details.', 'اختر التواريخ، ثم تصفح السيارات وأرسل طلب الحجز. سيؤكد فريقنا التوفر والتفاصيل.')),
      (_t('Ma réservation est-elle confirmée immédiatement ?', 'Is my booking confirmed immediately?', 'هل يتم تأكيد الحجز فوراً؟'), _t('Non. Votre demande doit être vérifiée par notre équipe. La réservation est confirmée uniquement après validation.', 'No. Your request must be reviewed by our team. The booking is confirmed only after approval.', 'لا. يجب مراجعة طلبك من فريقنا، ولا يتم تأكيد الحجز إلا بعد الموافقة.')),
      (_t('Où la livraison est-elle gratuite ?', 'Where is delivery free?', 'أين يتوفر التوصيل المجاني؟'), _t('La livraison est gratuite à Mohammedia uniquement. Pour les autres lieux, contactez-nous : des frais peuvent s’appliquer selon la distance.', 'Delivery is free in Mohammedia only. For other places, contact us: fees may apply depending on distance.', 'التوصيل مجاني في المحمدية فقط. للأماكن الأخرى تواصل معنا: قد تُطبق رسوم حسب المسافة.')),
      (_t('Proposez-vous une livraison à l’aéroport ?', 'Do you offer airport delivery?', 'هل توفرون التوصيل إلى المطار؟'), _t('Oui. La prise en charge ou le retour à l’aéroport Mohammed V est proposé comme service payant, sur demande.', 'Yes. Pick-up or drop-off at Mohammed V Airport is available as a paid service on request.', 'نعم، تتوفر خدمة الاستلام أو الإرجاع في مطار محمد الخامس مقابل رسوم وعند الطلب.')),
    ];
    return Container(
      color: AppColors.cream,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 64 : 88),
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('FAQ', style: TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text(_t('Questions fréquentes', 'Frequently asked questions', 'الأسئلة الشائعة'), style: TextStyle(color: AppColors.ink, fontSize: compact ? 27 : 33, fontWeight: FontWeight.w900, letterSpacing: -1)),
          const SizedBox(height: 22),
          Container(
            decoration: BoxDecoration(color: const Color(0xFFFAF9F7), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFEAE6DF))),
            child: Column(children: [
              for (var i = 0; i < questions.length; i++) ...[
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                  iconColor: const Color(0xFFB58A4A),
                  collapsedIconColor: AppColors.muted,
                  title: Text(questions[i].$1, style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800)),
                  children: [Align(alignment: AlignmentDirectional.centerStart, child: Text(questions[i].$2, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.65)))],
                ),
                if (i != questions.length - 1) const Divider(height: 1, indent: 20, endIndent: 20, color: Color(0xFFEAE6DF)),
              ],
            ]),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(builder: (context, constraints) {
            final message = Text(
              _t('Prêt à organiser votre prochain trajet ?', 'Ready to plan your next trip?', 'هل أنت مستعد لتخطيط رحلتك القادمة؟'),
              style: const TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
            );
            final action = FilledButton(
              onPressed: _scrollToBooking,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB58A4A), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15), shape: const StadiumBorder()),
              child: Text(_t('Réserver', 'Book now', 'احجز الآن')),
            );
            if (constraints.maxWidth < 520) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                message,
                const SizedBox(height: 12),
                Align(alignment: AlignmentDirectional.centerStart, child: action),
              ]);
            }
            return Row(children: [Expanded(child: message), const SizedBox(width: 12), action]);
          }),
        ]),
      )),
    );
  }

  Widget _buildTrustSection(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Container(
      color: AppColors.stone,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 28, vertical: compact ? 64 : 80),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('VOTRE TRANQUILLITÉ, NOTRE PRIORITÉ', 'YOUR PEACE OF MIND, OUR PRIORITY', 'راحتك وطمأنينتك أولويتنا'), style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: 1.8, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(_siteT('trustTitle', 'Louez en toute confiance.', 'Rent with confidence.', 'استأجر بكل ثقة.'), style: TextStyle(color: AppColors.ink, fontSize: 29, fontWeight: FontWeight.w800)),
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
                    childAspectRatio: columns == 1 ? 1.85 : 1.65,
                    children: [
                      _TrustCard(icon: Icons.verified_user_outlined, title: _t('Confiance & transparence', 'Trust & transparency', 'الثقة والشفافية'), body: _t('Des informations claires à chaque étape de votre location.', 'Clear information at every step of your rental.', 'معلومات واضحة في كل مرحلة من مراحل الإيجار.')),
                      _TrustCard(icon: Icons.support_agent_rounded, title: _t('À votre écoute', 'Here to help', 'في خدمتكم'), body: _t('Une équipe disponible pour vous accompagner.', 'Our team is available to assist you.', 'فريقنا رهن إشارتكم لمساعدتكم.')),
                      _TrustCard(icon: Icons.directions_car_filled_outlined, title: _t('Des véhicules suivis', 'Well-maintained cars', 'سيارات تتم صيانتها'), body: _t('Une flotte préparée pour prendre la route sereinement.', 'A fleet prepared for a smooth journey.', 'أسطول سيارات جاهز لرحلة مريحة وآمنة.')),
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
      decoration: const BoxDecoration(
        color: AppColors.forestDeep,
        border: Border(top: BorderSide(color: AppColors.brass, width: 3)),
      ),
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
                  final brand = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(14)), child: Image.asset('assets/images/logo/logo.png', width: 150, height: 58, fit: BoxFit.contain)),
                      const SizedBox(height: 10),
                      SizedBox(width: 290, child: Text(_t('Location de voitures simple et confortable au Maroc.', 'Simple and comfortable car rental in Morocco.', 'تأجير سيارات سهل ومريح في المغرب.'), style: const TextStyle(color: Colors.white70, height: 1.5))),
                    ],
                  );
                  final contact = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('CONTACT & AGENCE', style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
                      SizedBox(height: 12),
                      _FooterLine(icon: Icons.location_on_outlined, text: _siteValue('footerAddress', 'GH3 IMM6 Magasin 2, Mohammedia, Maroc')),
                      SizedBox(height: 9),
                      _FooterLine(icon: Icons.phone_outlined, text: _siteValue('footerPhone', '07 03 188 777 · 07 03 188 877')),
                      SizedBox(height: 9),
                      _FooterLine(icon: Icons.access_time, text: _siteValue('footerHours', _t('Horaires d’ouverture', 'Opening hours', 'أوقات العمل'))),
                    ],
                  );
                  if (compact) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [brand, const SizedBox(height: 30), contact]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(flex: 3, child: brand),
                      const SizedBox(width: 28),
                      SizedBox(width: 360, child: contact),
                    ],
                  );
                },
              ),
              const SizedBox(height: 34),
              const Divider(color: Color(0x33FFFFFF)),
              const SizedBox(height: 16),
              Wrap(spacing: 18, children: [
                TextButton(onPressed: () => context.push('/conditions?lang=${_language.toLowerCase()}'), child: Text(_t('Conditions de location', 'Rental conditions', 'شروط الإيجار'), style: const TextStyle(color: Color(0xFFE0C58F), fontWeight: FontWeight.w700))),
                TextButton(onPressed: () => context.push('/my-bookings'), child: Text(_t('Suivre ma demande', 'Track my request', 'تتبع طلبي'), style: const TextStyle(color: Color(0xFFE0C58F), fontWeight: FontWeight.w700))),
              ]),
              Text(_t('© AUTO LOCATION ANDALOUSS — Tous droits réservés.', '© AUTO LOCATION ANDALOUSS — All rights reserved.', '© AUTO LOCATION ANDALOUSS — جميع الحقوق محفوظة.'), style: TextStyle(color: Colors.white54, fontSize: 11)),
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


class _PreferenceMenu extends StatelessWidget {
  const _PreferenceMenu({required this.language, required this.currency, required this.onLanguageChanged, required this.onCurrencyChanged});
  final String language;
  final String currency;
  final ValueChanged<String> onLanguageChanged;
  final ValueChanged<String> onCurrencyChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: [
      PopupMenuButton<String>(
        tooltip: 'Langue',
        onSelected: onLanguageChanged,
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'FR', child: Text('🇫🇷  Français')),
          PopupMenuItem(value: 'EN', child: Text('🇬🇧  English')),
          PopupMenuItem(value: 'AR', child: Text('🇲🇦  العربية')),
        ],
        child: _PreferencePill(icon: Icons.language_rounded, value: language == 'FR' ? 'FR' : language == 'EN' ? 'EN' : 'AR'),
      ),
      PopupMenuButton<String>(
        tooltip: 'Devise',
        onSelected: onCurrencyChanged,
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'MAD', child: Text('MAD — Dirham')),
          PopupMenuItem(value: 'EUR', child: Text('EUR — Euro')),
          PopupMenuItem(value: 'USD', child: Text('USD — Dollar')),
        ],
        child: _PreferencePill(icon: Icons.currency_exchange_rounded, value: currency),
      ),
    ],
  );
}

class _PreferencePill extends StatelessWidget {
  const _PreferencePill({required this.icon, required this.value});
  final IconData icon;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30), border: Border.all(color: AppColors.border)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 16, color: AppColors.ink), const SizedBox(width: 6), Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.ink))]),
  );
}

class _BookingField extends StatelessWidget {
  const _BookingField({required this.icon, required this.label, required this.value, required this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: .30),
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Icon(icon, color: const Color(0xFF245B4B), size: 19),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: Color(0xFF718079), fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF172521), fontSize: 12, fontWeight: FontWeight.w800)),
          ])),
          if (label != 'PRISE EN CHARGE' && label != 'PICK-UP LOCATION' && label != 'مكان الاستلام') const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF718079), size: 17),
        ]),
      ),
    ),
  );
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.imageUrl,
    required this.icon,
    required this.tag,
    required this.title,
    required this.body,
    required this.accent,
  });

  final String imageUrl;
  final IconData icon;
  final String tag;
  final String title;
  final String body;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7E3DA)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F2B24),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.forest, AppColors.forestDeep],
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.landscape_outlined,
                        color: AppColors.goldLight,
                        size: 42,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent
                          ? const Color(0xFFF3EBDD)
                          : const Color(0xFFEAF1EC),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      icon,
                      color: accent
                          ? const Color(0xFFB58A4A)
                          : const Color(0xFF245B4B),
                      size: 22,
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .94),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        color: accent
                            ? const Color(0xFF8A6735)
                            : const Color(0xFF718079),
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .7,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(17, 14, 17, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF172521),
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Expanded(
                    child: Text(
                      body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF718079),
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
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
          width: 172,
          height: 78,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.directions_car_filled_rounded, color: AppColors.gold, size: 23),
          ),
        ),
        const SizedBox(width: 0),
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

class _CarCard extends StatelessWidget {
  const _CarCard({required this.name,required this.imagePath,required this.fuel,required this.transmission,required this.price,required this.perDay,required this.reserveLabel,required this.onTap,this.luggage,this.seats,this.imageUrl,this.soldOut=false,this.leftCount,this.soldOutLabel='Indisponible'});
  final String name,imagePath,fuel,transmission,price,perDay,reserveLabel;
  final String? luggage,seats,imageUrl;
  final VoidCallback onTap;
  final bool soldOut;
  final int? leftCount;
  final String soldOutLabel;
  @override
  Widget build(BuildContext context) {
    final compact=MediaQuery.sizeOf(context).width<700;
    return TweenAnimationBuilder<double>(tween:Tween(begin:.97,end:1),duration:const Duration(milliseconds:420),curve:Curves.easeOutCubic,builder:(context,v,child)=>Transform.scale(scale:v,child:child),child:Material(
      color:Colors.white,borderRadius:BorderRadius.circular(23),clipBehavior:Clip.antiAlias,
      child: InkWell(onTap:soldOut?null:onTap,child:Container(decoration:BoxDecoration(borderRadius:BorderRadius.circular(23),border:Border.all(color:const Color(0xFFE8E0D3)),boxShadow:const [BoxShadow(color:Color(0x120F2B24),blurRadius:25,offset:Offset(0,10))]),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Expanded(flex:6,child:Stack(fit:StackFit.expand,children:[
          const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFFF8F7F3),Color(0xFFECE8DF)]))),
          Positioned.fill(child:Opacity(opacity:soldOut ? 0.45 : 1,child:CarPhoto(imageUrl:imageUrl,assetPath:imagePath,padding:const EdgeInsets.fromLTRB(12,30,12,6)))),
          if(leftCount!=null&&leftCount!>0)Positioned(top:14,right:14,child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),decoration:BoxDecoration(color:leftCount==1?const Color(0xFFFFF1DC):const Color(0xFFE6F2EC),borderRadius:BorderRadius.circular(30)),child:Text(leftCount==1?'DERNIÈRE VOITURE':'$leftCount DISPONIBLES',style:TextStyle(color:leftCount==1?const Color(0xFF9A6A1E):AppColors.green,fontSize:8,letterSpacing:.8,fontWeight:FontWeight.w900)))),
          Positioned(top:14,left:14,child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),decoration:BoxDecoration(color:Colors.white.withValues(alpha:.92),borderRadius:BorderRadius.circular(30)),child:Text(soldOut?soldOutLabel.toUpperCase():'SÉLECTION ANDALOUSS',style:TextStyle(color:soldOut?const Color(0xFF9F3028):AppColors.forestDeep,fontSize:8,letterSpacing:.8,fontWeight:FontWeight.w900)))),
        ])),
        Expanded(flex:5,child:Padding(padding:EdgeInsets.fromLTRB(compact?15:19,13,compact?15:19,15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(name,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:AppColors.forestDeep,fontSize:compact?19:21,fontWeight:FontWeight.w900,letterSpacing:-.5)),
          const SizedBox(height:11),
          Wrap(spacing:7,runSpacing:7,children:[
            _CarFeatureChip(icon:Icons.local_gas_station_outlined,label:fuel),
            _CarFeatureChip(icon:Icons.settings_input_component_outlined,label:transmission),
            if(seats!=null)_CarFeatureChip(icon:Icons.airline_seat_recline_normal,label:seats!),
            if(luggage!=null)_CarFeatureChip(icon:Icons.luggage_outlined,label:luggage!),
          ]),
          const Spacer(),
          Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('À PARTIR DE',style:TextStyle(color:AppColors.muted,fontSize:8,letterSpacing:1,fontWeight:FontWeight.w900)),
              const SizedBox(height:3),
              Row(crossAxisAlignment:CrossAxisAlignment.baseline,textBaseline:TextBaseline.alphabetic,children:[Flexible(child:Text(price,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:AppColors.forestDeep,fontSize:compact?19:22,fontWeight:FontWeight.w900))),const SizedBox(width:4),Text(perDay,style:const TextStyle(color:AppColors.muted,fontSize:10))]),
            ])),
            const SizedBox(width:8),
            FilledButton(onPressed:soldOut?null:onTap,style:FilledButton.styleFrom(disabledBackgroundColor:const Color(0xFFD9D4C8),backgroundColor:AppColors.forestDeep,foregroundColor:Colors.white,elevation:0,padding:EdgeInsets.symmetric(horizontal:compact?12:17,vertical:15),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13)),textStyle:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),child:Row(mainAxisSize:MainAxisSize.min,children:[Text(soldOut?soldOutLabel:reserveLabel),if(!soldOut)...[const SizedBox(width:6),const Icon(Icons.arrow_forward_rounded,size:14)]])),
          ]),
        ]))),
      ]))),
    ));
  }
}
class _CarFeatureChip extends StatelessWidget {
  const _CarFeatureChip({required this.icon,required this.label});
  final IconData icon; final String label;
  @override Widget build(BuildContext context)=>Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:7),decoration:BoxDecoration(color:const Color(0xFFF7F5F0),borderRadius:BorderRadius.circular(9)),child:Row(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:13,color:AppColors.brassDeep),const SizedBox(width:5),Text(label,style:const TextStyle(color:AppColors.forestDeep,fontSize:10,fontWeight:FontWeight.w700))]));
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
      Expanded(child: Text(text, softWrap: true, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.45))),
    ],
  );
}
).hasMatch(arrivalTime)) {
        throw StateError(data['message']?.toString() ?? 'Flight arrival date/time unavailable.');
      }
      if (!mounted) return;
      setState(() {
        _flightInfo = data;
        _airportArrivalTime = arrivalTime;
        _startTime = arrivalTime;
        _rangeStart = arrivalDate;
        _rangeEnd = null;
        _focusedDay = arrivalDate.add(const Duration(days: 1));
        _calendarExpanded = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Vol vérifié : arrivée le ', 'Flight verified: arrival on ', 'تم التحقق من الرحلة: الوصول يوم ') + _dateLabel(arrivalDate) + ' · ' + arrivalTime)));
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Flight lookup failed.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))));
    } finally {
      if (mounted) setState(() => _flightLookupLoading = false);
    }
  }

  Future<void> _loadAvailability() async {
    final s = _rangeStart;
    final e = _rangeEnd;
    if (s == null || e == null) return;
    setState(() { _checkingStock = true; _stockFailed = false; _stock = {}; });
    try {
      final res = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('getModelAvailability')
          .call({'startDate': CarBookingPage.formatDate(s), 'endDate': CarBookingPage.formatDate(e), 'startTime': _startTime, 'endTime': _endTime, 'airportPickup': _airportPickup});
      final raw = (res.data as Map)['availability'] as Map;
      final next = <String, int>{};
      raw.forEach((key, value) {
        final m = value as Map;
        next[key.toString()] = (m['free'] as num?)?.toInt() ?? 0;
      });
      if (!mounted || s != _rangeStart || e != _rangeEnd) return;
      setState(() { _stock = next; _checkingStock = false; });
    } catch (_) {
      // Unknown: the server still refuses a sold-out car when the request is sent.
      if (mounted) setState(() { _checkingStock = false; _stockFailed = true; });
    }
  }

  void _findCar() {
    if (_rangeStart == null || _rangeEnd == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Veuillez sélectionner vos dates de départ et de retour.', 'Please select your pick-up and return dates.', 'يرجى اختيار تاريخ الاستلام والإرجاع.'))),
      );
      return;
    }
    if (!_rangeEnd!.isAfter(_rangeStart!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('La date de retour doit être après la date de départ.', 'The return date must be after the pick-up date.', 'يجب أن يكون تاريخ الإرجاع بعد تاريخ الاستلام.'))),
      );
      return;
    }
    if (_airportPickup && (_flightInfo == null || _airportArrivalTime == null)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Vérifiez votre numéro de vol avant de rechercher les voitures.', 'Verify your flight number before searching for cars.', 'تحقق من رقم رحلتك قبل البحث عن السيارات.'))));
      return;
    }
    setState(() => _hasSearched = true);
    _loadAvailability();
    // The results are only built on the next frame, so scroll after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _fleetKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final models = initialCarModels.where((model) => model.isVisible).toList();

    return Directionality(
      textDirection: _language == 'AR' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
      body: Stack(children: [
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: Firebase.apps.isEmpty
            ? const Stream<DocumentSnapshot<Map<String, dynamic>>>.empty()
            : FirebaseFirestore.instance.collection('siteContent').doc('home').snapshots(),
        builder: (context, contentSnapshot) {
          _siteContent = contentSnapshot.data?.data() ?? const {};
          return SelectionArea(
            child: CustomScrollView(
              slivers: [
            SliverToBoxAdapter(child: _buildNavigation(context)),
            SliverToBoxAdapter(child: _buildHeroAndCalendar(context)),
            if (_hasSearched)
              SliverToBoxAdapter(child: _buildFleetWithLiveRates(context, models)),
            if (_siteContent['showServices'] != false) SliverToBoxAdapter(child: Reveal(child: _buildServices(context))),
            if (_siteContent['showHowItWorks'] != false) SliverToBoxAdapter(child: Reveal(child: _buildHowItWorks(context))),
            if (_siteContent['showShowcase'] != false) SliverToBoxAdapter(child: Reveal(child: _buildMoroccoShowcase(context))),
            if (_siteContent['showDelivery'] != false) SliverToBoxAdapter(child: Reveal(child: _buildDeliveryCoverage(context))),
            if (_siteContent['showFaq'] != false) SliverToBoxAdapter(child: Reveal(child: _buildFaq(context))),
            if (_siteContent['showTrust'] != false) SliverToBoxAdapter(child: Reveal(child: _buildTrustSection(context))),
            SliverToBoxAdapter(child: const CustomerReviewsSection()),
            SliverToBoxAdapter(child: _buildFooter(context)),
              ],
            ),
          );
        },
      ),
      ChatWidget(english: _language == 'EN'),
      ]),
    ));
  }

  Widget _buildNavigation(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 1450;
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.cream,
            border: Border(bottom: BorderSide(color: AppColors.hairline)),
          ),
          padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: 10),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1500),
              child: Row(
                children: [
                  const _BrandMark(),
                  const Spacer(),
                  if (!compact) ...[
                    _NavLink(label: _t('Accueil', 'Home', 'الرئيسية'), onTap: () {}),
                    _NavLink(label: _t('Nos voitures', 'Our cars', 'سياراتنا'), onTap: () => _scrollToFleet()),
                    _NavLink(label: _t('Contact', 'Contact', 'اتصل بنا'), onTap: () => _scrollToFooter()),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _scrollToBooking,
                      icon: const Icon(Icons.search_rounded, size: 17),
                      label: Text(_t('Trouver une voiture', 'Find a car', 'ابحث عن سيارة')),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.ink,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                        shape: const StadiumBorder(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PreferenceMenu(
                      language: _language,
                      currency: _currency,
                      onLanguageChanged: (value) => setState(() => _language = value),
                      onCurrencyChanged: (value) => setState(() => _currency = value),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/my-bookings'),
                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                      label: Text(_t('Mes réservations', 'My bookings', 'حجوزاتي')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ] else
                    PopupMenuButton<String>(
                      tooltip: _t('Menu', 'Menu', 'القائمة'),
                      icon: const Icon(Icons.menu_rounded, color: AppColors.ink),
                      onSelected: (value) {
                        if (value == 'bookings') context.go('/my-bookings');
                        if (value == 'fleet') _scrollToFleet();
                        if (value == 'find') _scrollToBooking();
                        if (value == 'contact') _scrollToFooter();
                        if (value == 'lang') _showLanguageMenu();
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(value: 'find', child: Text(_t('Trouver une voiture', 'Find a car', 'ابحث عن سيارة'))),
                        PopupMenuItem(value: 'fleet', child: Text(_t('Nos voitures', 'Our cars', 'سياراتنا'))),
                        PopupMenuItem(value: 'bookings', child: Text(_t('Mes réservations', 'My bookings', 'حجوزاتي'))),
                        PopupMenuItem(value: 'contact', child: Text(_t('Contact', 'Contact', 'اتصل بنا'))),
                        PopupMenuItem(value: 'lang', child: Text(_t('Langue / Currency', 'Language / Currency', 'اللغة / العملة'))),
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
    final compact = MediaQuery.sizeOf(context).width < 760;
    return Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            _heroAsset,
            fit: BoxFit.cover,
            alignment: compact ? const Alignment(0.62, 0) : const Alignment(0.5, 0.25),
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) => const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.forest, AppColors.forestDeep, Color(0xFF101B18)],
                ),
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xE60B211C), Color(0xA60B211C), Color(0x6B0B211C)],
                stops: [0, 0.58, 1],
              ),
            ),
          ),
        ),
        _heroContent(compact),
      ],
    );
  }

  Widget _heroContent(bool compact) {
    final width = MediaQuery.sizeOf(context).width;
    final intro = Column(
      crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppColors.goldLight.withValues(alpha: .55)),
          ),
          child: Text(
            _t('LOCATION ANDALOUSS  ·  MOHAMMEDIA', 'LOCATION ANDALOUSS  ·  MOHAMMEDIA', 'لوكيشن أندلس  ·  المحمدية'),
            style: TextStyle(color: AppColors.goldLight, fontSize: 10, letterSpacing: tracking(context, 1.6), fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          _siteT('heroTitle', 'La liberté de\nprendre la route.', 'The freedom\nto hit the road.', 'حرية الانطلاق\nنحو الطريق.'),
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? (width < 390 ? 36 : 42) : 66,
            height: 1.02,
            letterSpacing: tracking(context, compact ? -1.2 : -2.8),
            fontWeight: FontWeight.w900,
            shadows: const [Shadow(color: Color(0x66000000), blurRadius: 22, offset: Offset(0, 5))],
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510),
          child: Text(
            _siteT('heroSubtitle', 'Votre prochaine escapade commence ici. Choisissez vos dates et trouvez la voiture idéale.', 'Your next getaway starts here. Choose your dates and find the right car.', 'رحلتك القادمة تبدأ من هنا. اختر تواريخك واعثر على السيارة المناسبة.'),
            textAlign: compact ? TextAlign.center : TextAlign.start,
            style: TextStyle(color: Colors.white.withValues(alpha: .9), fontSize: compact ? 14 : 17, height: 1.7, fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 25),
        Wrap(
          alignment: compact ? WrapAlignment.center : WrapAlignment.start,
          spacing: 18,
          runSpacing: 10,
          children: [
            _heroTrustItem(Icons.verified_user_outlined, _t('Réservation vérifiée', 'Verified booking', 'حجز موثوق')),
            _heroTrustItem(Icons.location_on_outlined, _t('Départ de Mohammedia', 'Based in Mohammedia', 'الانطلاق من المحمدية')),
          ],
        ),
      ],
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 0 : 720),
      child: Padding(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 34, compact ? 48 : 72, compact ? 16 : 34, compact ? 30 : 54),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: compact
                ? Column(children: [intro, const SizedBox(height: 30), _buildBookingPanel()])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 11, child: intro),
                      const SizedBox(width: 52),
                      Expanded(flex: 9, child: _buildBookingPanel()),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _heroTrustItem(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: AppColors.goldLight, size: 17),
      const SizedBox(width: 7),
      Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    ],
  );

  Widget _buildBookingPanel() {
    final compact = MediaQuery.sizeOf(context).width < 900;
    // Keep the calendar collapsed on every screen until the visitor chooses dates.
    final showCalendar = _calendarExpanded;
    return Container(
      key: _bookingKey,
      padding: EdgeInsets.all(compact ? 17 : 22),
      decoration: BoxDecoration(
        // Soft glass effect: let the hero photograph show through the booking panel.
        color: Colors.white.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white.withValues(alpha: .38)),
        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 42, offset: Offset(0, 18))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .34), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withValues(alpha: .42))),
              child: const Icon(Icons.event_available_rounded, color: AppColors.brassDeep, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_t('Planifiez votre location', 'Plan your rental', 'خطط لرحلتك'), style: const TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(_t('Trouvez les voitures disponibles', 'Find available cars', 'اعثر على السيارات المتاحة'), style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w500)),
            ])),
          ]),
          const SizedBox(height: 20),
          _BookingField(icon: Icons.location_on_outlined, label: _t('LIEU DE PRISE EN CHARGE', 'PICK-UP LOCATION', 'مكان الاستلام'), value: _airportPickup ? 'Aéroport Mohammed V' : 'Mohammedia', onTap: () {}),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final stacked = constraints.maxWidth < 420;
            final pickup = _BookingField(icon: Icons.calendar_month_outlined, label: _t('DÉPART', 'PICK-UP', 'الاستلام'), value: _dateLabel(_rangeStart), onTap: () => setState(() => _calendarExpanded = !_calendarExpanded));
            final dropoff = _BookingField(icon: Icons.calendar_month_outlined, label: _t('RETOUR', 'RETURN', 'الإرجاع'), value: _dateLabel(_rangeEnd), onTap: () => setState(() => _calendarExpanded = !_calendarExpanded));
            if (stacked) return Column(children: [pickup, const SizedBox(height: 10), dropoff]);
            return Row(children: [Expanded(child: pickup), const SizedBox(width: 10), Expanded(child: dropoff)]);
          }),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .30), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white.withValues(alpha: .45))),
            child: Row(children: [
              const Icon(Icons.flight_takeoff_rounded, color: AppColors.forestDeep, size: 19),
              const SizedBox(width: 9),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_t('PRISE EN CHARGE À L’AÉROPORT', 'AIRPORT PICK-UP', 'الاستلام من المطار'), style: const TextStyle(color: AppColors.ink, fontSize: 10, fontWeight: FontWeight.w900)),
                Text(_t('Vérifier un vol et son heure d’arrivée', 'Verify a flight and its arrival time', 'تحقق من الرحلة ووقت وصولها'), style: const TextStyle(color: AppColors.muted, fontSize: 10)),
              ])),
              Switch(value: _airportPickup, activeThumbColor: AppColors.forest, onChanged: (v) => setState(() {
                _airportPickup = v;
                _flightInfo = null;
                _airportArrivalTime = null;
                _rangeStart = null;
                _rangeEnd = null;
                _calendarExpanded = false;
                _hasSearched = false;
                if (!v) _startTime = '10:00';
              })),
            ]),
          ),
          if (_airportPickup) ...[
            const SizedBox(height: 10),
            TextField(controller: _flightNumberController, textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {
                _flightInfo = null;
                _airportArrivalTime = null;
                _rangeStart = null;
                _rangeEnd = null;
                _hasSearched = false;
              }),
              decoration: InputDecoration(labelText: _t('Numéro de vol obligatoire', 'Flight number required', 'رقم الرحلة مطلوب'), hintText: 'Ex. AT 205', prefixIcon: const Icon(Icons.flight_outlined), filled: true, fillColor: Colors.white.withValues(alpha: .55))),
            const SizedBox(height: 8),
            if (_flightInfo == null)
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: _flightLookupLoading || _flightNumberController.text.trim().isEmpty ? null : _lookupFlightForSearch,
                icon: _flightLookupLoading ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.travel_explore_rounded, size: 17),
                label: Text(_t('Vérifier le vol', 'Verify flight', 'تحقق من الرحلة')),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.forestDeep, side: const BorderSide(color: AppColors.forest), minimumSize: const Size.fromHeight(43)))),
            if (_flightInfo != null) Padding(padding: const EdgeInsets.only(top: 8), child: Container(
              width: double.infinity, padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(11)),
              child: Text('${_flightInfo!['flightNumber']} · ${_flightInfo!['airline'] ?? ''} · ${_t('Arrivée le', 'Arrival on', 'الوصول يوم')} ${_dateLabel(_rangeStart)} · ${_airportArrivalTime ?? ''}', style: const TextStyle(color: AppColors.forestDeep, fontSize: 11, fontWeight: FontWeight.w800)))),
          ],
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final stacked = constraints.maxWidth < 420;
            final start = _airportPickup
                ? Container(height: 54, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .42), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: .55))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_t('ARRIVÉE DU VOL', 'FLIGHT ARRIVAL', 'وصول الرحلة'), style: const TextStyle(color: AppColors.muted, fontSize: 9, fontWeight: FontWeight.w800)),
                      Text(_airportArrivalTime ?? '—', style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w900))]))
                : TimeSlotField(label: _t('HEURE DE DÉPART', 'PICK-UP TIME', 'ساعة الاستلام'), value: _startTime, onChanged: (v) => setState(() { _startTime = v; _hasSearched = false; }));
            final end = TimeSlotField(label: _t('HEURE DE RETOUR', 'RETURN TIME', 'ساعة الإرجاع'), slots: kReturnSlots, value: _endTime, onChanged: (v) => setState(() { _endTime = v; _hasSearched = false; }));
            if (stacked) return Column(children: [start, const SizedBox(height: 10), end]);
            return Row(children: [Expanded(child: start), const SizedBox(width: 10), Expanded(child: end)]);
          }),
          const SizedBox(height: 17),
          if (showCalendar) ...[
            Container(
              padding: EdgeInsets.all(compact ? 7 : 12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .28), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white.withValues(alpha: .42))),
              child: TableCalendar(
                firstDay: _airportPickup && _rangeStart != null
                    ? DateUtils.dateOnly(_rangeStart!.add(const Duration(days: 1)))
                    : _calendarToday,
                lastDay: (() {
                  final normalLast = _calendarToday.add(const Duration(days: 730));
                  final airportFirst = _airportPickup && _rangeStart != null
                      ? DateUtils.dateOnly(_rangeStart!.add(const Duration(days: 1)))
                      : _calendarToday;
                  return airportFirst.isAfter(normalLast) ? airportFirst : normalLast;
                })(),
                focusedDay: (() {
                  final first = _airportPickup && _rangeStart != null
                      ? DateUtils.dateOnly(_rangeStart!.add(const Duration(days: 1)))
                      : _calendarToday;
                  final normalLast = _calendarToday.add(const Duration(days: 730));
                  final last = first.isAfter(normalLast) ? first : normalLast;
                  final focused = DateUtils.dateOnly(_focusedDay);
                  if (focused.isBefore(first)) return first;
                  if (focused.isAfter(last)) return last;
                  return focused;
                })(),
                calendarFormat: CalendarFormat.month,
                rowHeight: compact ? 37 : 39,
                daysOfWeekHeight: 25,
                sixWeekMonthsEnforced: false,
                startingDayOfWeek: StartingDayOfWeek.monday,
                rangeSelectionMode: _airportPickup ? RangeSelectionMode.toggledOff : RangeSelectionMode.toggledOn,
                rangeStartDay: _airportPickup ? null : _rangeStart,
                rangeEndDay: _airportPickup ? null : _rangeEnd,
                availableCalendarFormats: {CalendarFormat.month: _t('Mois', 'Month', 'الشهر')},
                headerStyle: HeaderStyle(
                  titleCentered: true,
                  formatButtonVisible: false,
                  leftChevronIcon: const Icon(Icons.chevron_left_rounded, color: AppColors.ink),
                  rightChevronIcon: const Icon(Icons.chevron_right_rounded, color: AppColors.ink),
                  titleTextStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.ink),
                  headerPadding: const EdgeInsets.symmetric(vertical: 5),
                  leftChevronMargin: const EdgeInsets.symmetric(horizontal: 4),
                  rightChevronMargin: const EdgeInsets.symmetric(horizontal: 4),
                ),
                daysOfWeekStyle: const DaysOfWeekStyle(
                  weekdayStyle: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 10),
                  weekendStyle: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 10),
                ),
                calendarStyle: CalendarStyle(
                  outsideDaysVisible: false,
                  defaultTextStyle: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w600),
                  weekendTextStyle: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w600),
                  todayDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.gold, width: 1.5)),
                  selectedDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                  rangeStartDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                  rangeEndDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                  withinRangeDecoration: const BoxDecoration(color: Color(0xFFEDE2CC), shape: BoxShape.circle),
                  rangeHighlightColor: const Color(0xFFEDE2CC),
                  selectedTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                  rangeStartTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                  rangeEndTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                ),
                selectedDayPredicate: _airportPickup ? (day) => isSameDay(_rangeEnd, day) : null,
                enabledDayPredicate: _airportPickup
                    ? (day) => _rangeStart != null && day.isAfter(_rangeStart!)
                    : null,
                onDaySelected: _airportPickup
                    ? (selectedDay, focusedDay) => setState(() {
                        _rangeEnd = selectedDay;
                        _focusedDay = focusedDay;
                        _hasSearched = false;
                      })
                    : null,
                onRangeSelected: _airportPickup ? null : (start, end, focusedDay) => setState(() {
                  _rangeStart = start;
                  _rangeEnd = end;
                  _focusedDay = focusedDay;
                  _hasSearched = false;
                }),
                onPageChanged: (focusedDay) => _focusedDay = focusedDay,
              ),
            ),
            const SizedBox(height: 15),
          ] else ...[
            OutlinedButton.icon(
              onPressed: () => setState(() => _calendarExpanded = true),
              icon: const Icon(Icons.calendar_month_rounded, size: 17),
              label: Text(_t('Ouvrir le calendrier', 'Open calendar', 'افتح التقويم')),
              style: OutlinedButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: .16), foregroundColor: AppColors.forestDeep, side: BorderSide(color: Colors.white.withValues(alpha: .58)), minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(width: double.infinity, child: _searchButton()),
          if (_calendarExpanded)
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => setState(() => _calendarExpanded = false),
                child: Text(_t('Masquer le calendrier', 'Hide calendar', 'إخفاء التقويم'), style: const TextStyle(color: AppColors.muted, fontSize: 11)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _searchButton() => FilledButton.icon(
    onPressed: _findCar,
    icon: const Icon(Icons.search_rounded, size: 18),
    label: Text(_t('Voir les voitures', 'Find cars', 'اعثر على سيارة')),
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.forestDeep.withValues(alpha: .70),
      foregroundColor: Colors.white,
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
    ),
  );

  Widget _buildMoroccoShowcase(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final stories = [
      (
        'https://images.unsplash.com/photo-1539020140153-e479b8c22e70?auto=format&fit=crop&w=1100&q=85',
        _t('VILLES & CULTURE', 'CITIES & CULTURE', 'المدن والثقافة'),
        _t('Des ruelles pleines de vie', 'Streets full of life', 'أزقة تنبض بالحياة'),
        _t('Prenez le temps de découvrir les médinas, les marchés et les adresses qui donnent au Maroc son caractère.', 'Take time to explore the medinas, markets and local places that give Morocco its character.', 'اكتشف المدن العتيقة والأسواق والأماكن التي تمنح المغرب طابعه الخاص.'),
      ),
      (
        'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1100&q=85',
        _t('GRANDS ESPACES', 'OPEN LANDSCAPES', 'الطبيعة الواسعة'),
        _t('La route est à vous', 'The road is yours', 'الطريق ينتظرك'),
        _t('Des paysages changeants, des haltes spontanées et la liberté de voyager à votre rythme.', 'Changing landscapes, spontaneous stops and the freedom to travel at your own pace.', 'مناظر متغيرة ومحطات عفوية وحرية السفر بإيقاعك الخاص.'),
      ),
      (
        'https://images.unsplash.com/photo-1518548419970-58e3b4079ab2?auto=format&fit=crop&w=1100&q=85',
        _t('ESCAPADES', 'GETAWAYS', 'رحلات قصيرة'),
        _t('Chaque trajet devient un souvenir', 'Make every drive a memory', 'اجعل كل رحلة ذكرى'),
        _t('Que ce soit pour un week-end ou un long séjour, partez confortablement depuis Mohammedia.', 'Whether it is a weekend away or a longer stay, set off comfortably from Mohammedia.', 'سواء لعطلة نهاية الأسبوع أو إقامة أطول، انطلق براحة من المحمدية.'),
      ),
    ];

    return Container(
      color: const Color(0xFFF7F5F0),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 58 : 78),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('INSPIREZ-VOUS', 'GET INSPIRED', 'استلهم رحلتك'), style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(
                _siteT('showcaseTitle', 'Le Maroc se découvre\naussi sur la route.', 'Discover more of Morocco\nalong the way.', 'اكتشف المزيد من المغرب\nعلى الطريق.'),
                style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 30 : 42, height: 1.08, fontWeight: FontWeight.w900, letterSpacing: -1.2),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: Text(
                  _siteT('showcaseSubtitle', 'Des escapades côtières aux villes historiques, trouvez l’inspiration pour votre prochain voyage.', 'From coastal escapes to historic cities, find inspiration for your next journey.', 'من الرحلات الساحلية إلى المدن التاريخية، استلهم وجهتك القادمة.'),
                  style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7),
                ),
              ),
              const SizedBox(height: 28),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900 ? 3 : constraints.maxWidth >= 600 ? 2 : 1;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: stories.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                      mainAxisExtent: compact ? 360 : 410,
                    ),
                    itemBuilder: (context, index) {
                      final story = stories[index];
                      return Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: const Color(0xFFE8E3DA)),
                          boxShadow: const [BoxShadow(color: Color(0x100F2B24), blurRadius: 24, offset: Offset(0, 10))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.network(
                                    story.$1,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(colors: [AppColors.forest, AppColors.forestDeep]),
                                      ),
                                      child: Center(child: Icon(Icons.landscape_outlined, color: AppColors.goldLight, size: 54)),
                                    ),
                                  ),
                                  Positioned(
                                    left: 14,
                                    top: 14,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(30)),
                                      child: Text(story.$2, style: const TextStyle(color: AppColors.forest, fontSize: 9, letterSpacing: 1, fontWeight: FontWeight.w900)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 5,
                              child: Padding(
                                padding: const EdgeInsets.all(19),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(story.$3, style: const TextStyle(color: AppColors.forestDeep, fontSize: 18, fontWeight: FontWeight.w900)),
                                    const SizedBox(height: 9),
                                    Expanded(child: Text(story.$4, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6))),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildServices(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Container(
      color: const Color(0xFFF6F4EF),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 60 : 84),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('NOS SERVICES', 'OUR SERVICES', 'خدماتنا'), style: TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Text(_siteT('servicesTitle', 'La location, en toute simplicité.', 'Car rental, made simple.', 'تأجير السيارات بكل سهولة.'), style: TextStyle(color: Color(0xFF172521), fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -1.1)),
              const SizedBox(height: 10),
              Text(_siteT('servicesSubtitle', 'Choisissez votre mode de livraison. Nous nous occupons du reste.', 'Choose your delivery option. We will take care of the rest.', 'اختر طريقة استلام السيارة، وسنتكفل بالباقي.'), style: TextStyle(color: Color(0xFF718079), fontSize: 14, height: 1.6)),
              const SizedBox(height: 28),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900 ? 3 : constraints.maxWidth >= 580 ? 2 : 1;
                return GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: columns == 1 ? 0.98 : 1.22,
                  children: [
                    _ServiceCard(imageUrl: 'https://images.unsplash.com/photo-1500375592092-40eb2168fd21?auto=format&fit=crop&w=1000&q=88', icon: Icons.local_shipping_outlined, tag: _t('GRATUIT', 'FREE', 'مجاني'), title: _t('Mohammedia', 'Mohammedia', 'المحمدية'), body: _t('Livraison gratuite à Mohammedia.', 'Free delivery in Mohammedia.', 'توصيل مجاني في المحمدية.'), accent: true),
                    _ServiceCard(imageUrl: 'https://images.unsplash.com/photo-1436491865332-7a61a109cc05?auto=format&fit=crop&w=1000&q=88', icon: Icons.flight_takeoff_rounded, tag: _t('SERVICE PAYANT', 'PAID SERVICE', 'خدمة مدفوعة'), title: _t('Transfert aéroport', 'Airport transfer', 'خدمة المطار'), body: _t('Prise en charge ou retour à l’aéroport Mohammed V, sur demande.', 'Pick-up or drop-off at Mohammed V Airport, on request.', 'استلام أو إرجاع السيارة في مطار محمد الخامس عند الطلب.'), accent: false),
                    _ServiceCard(imageUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1000&q=88', icon: Icons.location_on_outlined, tag: _t('HORS ZONE GRATUITE', 'OUTSIDE FREE ZONE', 'خارج نطاق التوصيل المجاني'), title: _t('Autres lieux sur demande', 'Other locations on request', 'مناطق أخرى عند الطلب'), body: _t('Pour les villes hors de notre zone de livraison gratuite, contactez-nous. Des frais peuvent s’appliquer selon la distance.', 'For locations outside our free delivery area, contact us. Additional fees may apply depending on distance.', 'للمناطق خارج نطاق التوصيل المجاني، يرجى التواصل معنا. قد تُطبق رسوم حسب المسافة.'), accent: false),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHowItWorks(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final steps = [
      (Icons.calendar_month_rounded, '01', _t('Choisissez vos dates', 'Choose your dates', 'اختر تواريخك'), _t('Indiquez vos dates de départ et de retour dans le calendrier.', 'Set your pick-up and return dates in the calendar.', 'حدد تاريخ الاستلام والإرجاع في التقويم.')),
      (Icons.directions_car_filled_rounded, '02', _t('Sélectionnez un modèle', 'Choose a model', 'اختر السيارة'), _t('Comparez nos modèles et consultez les détails de chaque voiture.', 'Explore our models and review each car’s details.', 'تصفح سياراتنا واطلع على تفاصيل كل سيارة.')),
      (Icons.verified_outlined, '03', _t('Confirmez votre demande', 'Confirm your request', 'أكد طلبك'), _t('Envoyez votre demande. La réservation est confirmée après validation par notre équipe.', 'Send your request. Your booking is confirmed after our team reviews it.', 'أرسل طلبك. يتم تأكيد الحجز بعد مراجعته من فريقنا.')),
    ];
    return Container(
      color: AppColors.cream,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 64 : 88),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('COMMENT ÇA MARCHE', 'HOW IT WORKS', 'كيف تتم العملية'), style: const TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Text(_t('Votre location, en trois étapes.', 'Your rental in three simple steps.', 'استئجار سيارتك في ثلاث خطوات.'), style: TextStyle(color: AppColors.ink, fontSize: compact ? 27 : 34, fontWeight: FontWeight.w900, letterSpacing: -1.1)),
              const SizedBox(height: 12),
              Text(_t('Un parcours clair, de la recherche à la confirmation.', 'A clear journey, from your search to booking confirmation.', 'خطوات واضحة من البحث حتى تأكيد الحجز.'), style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.6)),
              const SizedBox(height: 30),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 850 ? 3 : constraints.maxWidth >= 560 ? 2 : 1;
                return GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: columns == 1 ? 1.48 : 1.22,
                  children: [
                    for (final step in steps)
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(color: const Color(0xFFFAF9F7), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFEAE6DF))),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Row(children: [
                            Container(width: 46, height: 46, decoration: BoxDecoration(color: const Color(0xFFF3EBDD), borderRadius: BorderRadius.circular(14)), child: Icon(step.$1, color: const Color(0xFFB58A4A), size: 22)),
                            const Spacer(),
                            Text(step.$2, style: const TextStyle(color: Color(0xFFC8C1B6), fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                          ]),
                          const SizedBox(height: 18),
                          Text(step.$3, style: const TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          Text(step.$4, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6)),
                        ]),
                      ),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDeliveryCoverage(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 820;
    final coverage = Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 24 : 34),
      decoration: BoxDecoration(
        color: const Color(0xFF173C35),
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF245B4B), Color(0xFF102B25)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.location_on_outlined, color: Color(0xFFB58A4A), size: 27),
        const SizedBox(height: 16),
        Text(_t('Livraison gratuite à Mohammedia', 'Free delivery in Mohammedia', 'توصيل مجاني في المحمدية'), style: const TextStyle(color: Colors.white, fontSize: 21, height: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Text(_t('Profitez de la livraison gratuite à', 'Enjoy free delivery in', 'استفد من التوصيل المجاني في'), style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13)),
        const SizedBox(height: 18),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final city in ['Mohammedia'])
            Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .09), borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.white24)), child: Text(city, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 22),
        const Divider(color: Colors.white24),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.flight_takeoff_rounded, color: Color(0xFFB58A4A), size: 20),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_t('Aéroport Mohammed V', 'Mohammed V Airport', 'مطار محمد الخامس'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(_t('Service de prise en charge et de retour payant, sur demande.', 'Paid pick-up and drop-off service available on request.', 'خدمة استلام وإرجاع مدفوعة عند الطلب.'), style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 12, height: 1.5)),
          ])),
        ]),
      ]),
    );
    final intro = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
      const Text('À VOTRE SERVICE', style: TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      Text(_t('La bonne voiture, au bon endroit.', 'The right car, where you need it.', 'السيارة المناسبة، في المكان المناسب.'), style: TextStyle(color: AppColors.ink, fontSize: compact ? 28 : 36, height: 1.12, fontWeight: FontWeight.w900, letterSpacing: -1.1)),
      const SizedBox(height: 14),
      Text(_t('Nous facilitons votre départ avec des options de livraison adaptées à votre destination.', 'We make getting on the road easier with delivery options suited to your destination.', 'نسهل انطلاقك بخيارات توصيل تناسب وجهتك.'), style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7)),
      const SizedBox(height: 18),
      Row(children: [
        const Icon(Icons.support_agent_rounded, color: Color(0xFFB58A4A), size: 20),
        const SizedBox(width: 9),
        Expanded(child: Text(_t('Un besoin particulier ? Contactez notre équipe.', 'Have a special request? Contact our team.', 'هل لديك طلب خاص؟ تواصل مع فريقنا.'), style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700))),
      ]),
    ]);
    return Container(
      color: const Color(0xFFF6F4EF),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: 68),
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1220),
        child: compact ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [intro, const SizedBox(height: 28), coverage]) : Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(child: intro), const SizedBox(width: 54), Expanded(child: coverage)]),
      )),
    );
  }

  void _showLanguageMenu() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_t('Langue et devise', 'Language and currency', 'اللغة والعملة'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: ['FR', 'EN', 'AR'].map((value) => ChoiceChip(label: Text(value), selected: _language == value, onSelected: (_) { setState(() => _language = value); Navigator.pop(context); })).toList()),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: ['MAD', 'EUR', 'USD'].map((value) => ChoiceChip(label: Text(value), selected: _currency == value, onSelected: (_) { setState(() => _currency = value); Navigator.pop(context); })).toList()),
          ]),
        ),
      ),
    );
  }

  Widget _buildFleetWithLiveRates(BuildContext context, List<CarModel> fallbackModels) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('carModels').snapshots(),
      builder: (context, snapshot) {
        // Offline, rules not deployed yet, or still loading: show the defaults.
        if (!snapshot.hasData) return _buildFleet(context, fallbackModels);
        final records = {for (final doc in snapshot.data!.docs) doc.id: doc.data()};
        final liveModels = <CarModel>[];
        for (final model in fallbackModels) {
          final r = records[model.id];
          if (r == null) {
            // Never edited in the admin: keep the default model.
            liveModels.add(model);
            continue;
          }
          // Only an explicit "hidden" removes a model from the site.
          if (r['isPublished'] == false) continue;
          String? text(String key) {
            final v = r[key];
            return v is String && v.trim().isNotEmpty ? v.trim() : null;
          }
          final rate = r['dailyRateMad'];
          final seats = r['seats'];
          final urls = r['imageUrls'];
          liveModels.add(CarModel(
            id: model.id,
            name: text('name') ?? model.name,
            dailyRateMad: rate is num ? rate.toDouble() : model.dailyRateMad,
            transmission: text('transmission') ?? model.transmission,
            fuel: text('fuel') ?? model.fuel,
            seats: seats is num ? seats.toInt() : model.seats,
            luggage: model.luggage,
            doors: model.doors,
            bootLiters: model.bootLiters,
            bodyType: model.bodyType,
            description: text('description') ?? model.description,
            imageUrls: urls is List
                ? urls.whereType<String>().where((u) => u.trim().isNotEmpty).toList()
                : model.imageUrls,
            isVisible: model.isVisible,
          ));
        }
        return _buildFleet(context, liveModels);
      },
    );
  }

  Widget _buildFleet(BuildContext context, List<CarModel> allModels) {
    // Show only the cars that are really free for these dates and hours.
    // If the check could not run, show everything (the server still refuses
    // a sold-out car when the request is sent).
    final models = (_checkingStock || _stockFailed)
        ? <CarModel>[]
        : allModels.where((m) => (_stock[m.id] ?? 0) > 0).toList();
    final freeCount = models.length;
    final compact = MediaQuery.sizeOf(context).width < 700;
    final start = _rangeStart;
    final end = _rangeEnd;
    final period = (start != null && end != null)
        ? _t('Du ${_dateLabel(start)} au ${_dateLabel(end)}', 'From ${_dateLabel(start)} to ${_dateLabel(end)}', 'من ${_dateLabel(start)} إلى ${_dateLabel(end)}')
        : '';
    return Container(
      key: _fleetKey,
      color: AppColors.cream,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 56 : 80),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(width: 28, height: 2, color: AppColors.brass),
                const SizedBox(width: 10),
                Text(_t('VOITURES DISPONIBLES', 'AVAILABLE CARS', 'السيارات المتوفرة'), style: TextStyle(color: AppColors.brassDeep, fontSize: 11, letterSpacing: tracking(context, 2.2), fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 14),
              Text(_t('Choisissez votre voiture', 'Choose your car', 'اختر سيارتك'), style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 28 : 40, height: 1.1, fontWeight: FontWeight.w900, letterSpacing: tracking(context, -1.2))),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (period.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.brassSoft, borderRadius: BorderRadius.circular(30)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.event_outlined, size: 15, color: AppColors.brassDeep),
                        const SizedBox(width: 6),
                        Text(period, style: const TextStyle(color: AppColors.brassDeep, fontSize: 12, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  if (!_checkingStock) Text(_stockFailed ? _t('Disponibilités non vérifiées (service indisponible). Réessayez ou contactez l’agence.', 'Availability could not be checked. Try again or contact the agency.', 'تعذر التحقق من التوفر. أعد المحاولة أو اتصل بالوكالة.') : _checkingStock ? _t('Vérification des disponibilités…', 'Checking availability…', 'جارٍ التحقق من التوفر…') : freeCount == 0 && _stock.isNotEmpty ? _t('Aucune voiture libre sur ces dates. Essayez d’autres dates.', 'No car is free on these dates. Try other dates.', 'لا توجد سيارة متوفرة في هذه التواريخ. جرّب تواريخ أخرى.') : _t('$freeCount modèle${freeCount > 1 ? 's' : ''} disponible${freeCount > 1 ? 's' : ''} sur ces dates. Touchez une voiture pour voir ses détails.', '$freeCount model${freeCount > 1 ? 's' : ''} available on these dates. Tap a car to see its details.', '$freeCount طرازات متوفرة في هذه التواريخ. اضغط على سيارة لعرض تفاصيلها.'), style: const TextStyle(color: AppColors.muted, fontSize: 14)),
                ],
              ),
              const SizedBox(height: 32),
              if (_checkingStock)
                Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: const CarShuttle()))
              else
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
                      mainAxisExtent: (constraints.maxWidth / columns * 0.82).clamp(390.0, 470.0).toDouble(),
                    ),
                    itemBuilder: (context, index) {
                      final model = models[index];
                      final imagePath = FleetImages.forModel(model.id) ?? '';
                      return _CarCard(
                        name: model.name,
                        imagePath: imagePath,
                        // Keep the Logan's original transparent product cut-out, like the other fleet cards.
                        imageUrl: model.id == 'dacia-logan' || model.imageUrls.isEmpty ? null : model.imageUrls.first,
                        fuel: model.fuel ?? _t('Selon véhicule', 'Vehicle dependent', 'حسب السيارة'),
                        transmission: model.transmission ?? _t('Selon véhicule', 'Vehicle dependent', 'حسب السيارة'),
                        luggage: model.luggage == null ? null : '${model.luggage} ${_t('valises', 'bags', 'حقائب')}',
                        seats: model.seats == null ? null : '${model.seats} ${_t('places', 'seats', 'مقاعد')}',
                        price: '${(model.dailyRateMad == null || model.dailyRateMad! < 200 ? 200 : model.dailyRateMad!).toStringAsFixed(0)} MAD',
                        perDay: _t('/ jour', '/ day', '/ يوم'),
                        reserveLabel: _t('Réservez', 'Reserve', 'احجز'),
                        soldOut: (_stock[model.id] ?? 1) < 1,
                        leftCount: _stock[model.id],
                        soldOutLabel: _t('Indisponible', 'Unavailable', 'غير متوفرة'),
                        onTap: () => _openCar(model.id),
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

  /// Opens the detail page, carrying the searched dates. `push` keeps the
  /// results (and the dates) here so the back button returns to them.
  void _openCar(String modelId) {
    final start = _rangeStart;
    final end = _rangeEnd;
    final params = <String, String>{};
    if (start != null && end != null) {
      params['start'] = CarBookingPage.formatDate(start);
      params['end'] = CarBookingPage.formatDate(end);
      params['st'] = _startTime;
      params['et'] = _endTime;
      if (_airportPickup && _flightInfo != null && _airportArrivalTime != null) {
        params['airport'] = '1';
        params['flight'] = _flightNumberController.text.trim().toUpperCase();
        params['arrival'] = _airportArrivalTime!;
        params['flightInfo'] = jsonEncode(_flightInfo);
      }
    }
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    context.push('/car/$modelId$query');
  }

  Widget _buildFaq(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final questions = [
      (_t('Comment réserver une voiture ?', 'How do I book a car?', 'كيف أحجز سيارة؟'), _t('Choisissez vos dates, consultez les modèles proposés puis envoyez votre demande de réservation. Notre équipe vous confirme la disponibilité et les détails.', 'Choose your dates, review the models shown, then send a booking request. Our team will confirm availability and the details.', 'اختر التواريخ، ثم تصفح السيارات وأرسل طلب الحجز. سيؤكد فريقنا التوفر والتفاصيل.')),
      (_t('Ma réservation est-elle confirmée immédiatement ?', 'Is my booking confirmed immediately?', 'هل يتم تأكيد الحجز فوراً؟'), _t('Non. Votre demande doit être vérifiée par notre équipe. La réservation est confirmée uniquement après validation.', 'No. Your request must be reviewed by our team. The booking is confirmed only after approval.', 'لا. يجب مراجعة طلبك من فريقنا، ولا يتم تأكيد الحجز إلا بعد الموافقة.')),
      (_t('Où la livraison est-elle gratuite ?', 'Where is delivery free?', 'أين يتوفر التوصيل المجاني؟'), _t('La livraison est gratuite à Mohammedia uniquement. Pour les autres lieux, contactez-nous : des frais peuvent s’appliquer selon la distance.', 'Delivery is free in Mohammedia only. For other places, contact us: fees may apply depending on distance.', 'التوصيل مجاني في المحمدية فقط. للأماكن الأخرى تواصل معنا: قد تُطبق رسوم حسب المسافة.')),
      (_t('Proposez-vous une livraison à l’aéroport ?', 'Do you offer airport delivery?', 'هل توفرون التوصيل إلى المطار؟'), _t('Oui. La prise en charge ou le retour à l’aéroport Mohammed V est proposé comme service payant, sur demande.', 'Yes. Pick-up or drop-off at Mohammed V Airport is available as a paid service on request.', 'نعم، تتوفر خدمة الاستلام أو الإرجاع في مطار محمد الخامس مقابل رسوم وعند الطلب.')),
    ];
    return Container(
      color: AppColors.cream,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 30, vertical: compact ? 64 : 88),
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('FAQ', style: TextStyle(color: Color(0xFFB58A4A), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text(_t('Questions fréquentes', 'Frequently asked questions', 'الأسئلة الشائعة'), style: TextStyle(color: AppColors.ink, fontSize: compact ? 27 : 33, fontWeight: FontWeight.w900, letterSpacing: -1)),
          const SizedBox(height: 22),
          Container(
            decoration: BoxDecoration(color: const Color(0xFFFAF9F7), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFEAE6DF))),
            child: Column(children: [
              for (var i = 0; i < questions.length; i++) ...[
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                  iconColor: const Color(0xFFB58A4A),
                  collapsedIconColor: AppColors.muted,
                  title: Text(questions[i].$1, style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800)),
                  children: [Align(alignment: AlignmentDirectional.centerStart, child: Text(questions[i].$2, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.65)))],
                ),
                if (i != questions.length - 1) const Divider(height: 1, indent: 20, endIndent: 20, color: Color(0xFFEAE6DF)),
              ],
            ]),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(builder: (context, constraints) {
            final message = Text(
              _t('Prêt à organiser votre prochain trajet ?', 'Ready to plan your next trip?', 'هل أنت مستعد لتخطيط رحلتك القادمة؟'),
              style: const TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
            );
            final action = FilledButton(
              onPressed: _scrollToBooking,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB58A4A), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15), shape: const StadiumBorder()),
              child: Text(_t('Réserver', 'Book now', 'احجز الآن')),
            );
            if (constraints.maxWidth < 520) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                message,
                const SizedBox(height: 12),
                Align(alignment: AlignmentDirectional.centerStart, child: action),
              ]);
            }
            return Row(children: [Expanded(child: message), const SizedBox(width: 12), action]);
          }),
        ]),
      )),
    );
  }

  Widget _buildTrustSection(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Container(
      color: AppColors.stone,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 28, vertical: compact ? 64 : 80),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('VOTRE TRANQUILLITÉ, NOTRE PRIORITÉ', 'YOUR PEACE OF MIND, OUR PRIORITY', 'راحتك وطمأنينتك أولويتنا'), style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: 1.8, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(_siteT('trustTitle', 'Louez en toute confiance.', 'Rent with confidence.', 'استأجر بكل ثقة.'), style: TextStyle(color: AppColors.ink, fontSize: 29, fontWeight: FontWeight.w800)),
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
                    childAspectRatio: columns == 1 ? 1.85 : 1.65,
                    children: [
                      _TrustCard(icon: Icons.verified_user_outlined, title: _t('Confiance & transparence', 'Trust & transparency', 'الثقة والشفافية'), body: _t('Des informations claires à chaque étape de votre location.', 'Clear information at every step of your rental.', 'معلومات واضحة في كل مرحلة من مراحل الإيجار.')),
                      _TrustCard(icon: Icons.support_agent_rounded, title: _t('À votre écoute', 'Here to help', 'في خدمتكم'), body: _t('Une équipe disponible pour vous accompagner.', 'Our team is available to assist you.', 'فريقنا رهن إشارتكم لمساعدتكم.')),
                      _TrustCard(icon: Icons.directions_car_filled_outlined, title: _t('Des véhicules suivis', 'Well-maintained cars', 'سيارات تتم صيانتها'), body: _t('Une flotte préparée pour prendre la route sereinement.', 'A fleet prepared for a smooth journey.', 'أسطول سيارات جاهز لرحلة مريحة وآمنة.')),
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
      decoration: const BoxDecoration(
        color: AppColors.forestDeep,
        border: Border(top: BorderSide(color: AppColors.brass, width: 3)),
      ),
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
                  final brand = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(14)), child: Image.asset('assets/images/logo/logo.png', width: 150, height: 58, fit: BoxFit.contain)),
                      const SizedBox(height: 10),
                      SizedBox(width: 290, child: Text(_t('Location de voitures simple et confortable au Maroc.', 'Simple and comfortable car rental in Morocco.', 'تأجير سيارات سهل ومريح في المغرب.'), style: const TextStyle(color: Colors.white70, height: 1.5))),
                    ],
                  );
                  final contact = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('CONTACT & AGENCE', style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
                      SizedBox(height: 12),
                      _FooterLine(icon: Icons.location_on_outlined, text: _siteValue('footerAddress', 'GH3 IMM6 Magasin 2, Mohammedia, Maroc')),
                      SizedBox(height: 9),
                      _FooterLine(icon: Icons.phone_outlined, text: _siteValue('footerPhone', '07 03 188 777 · 07 03 188 877')),
                      SizedBox(height: 9),
                      _FooterLine(icon: Icons.access_time, text: _siteValue('footerHours', _t('Horaires d’ouverture', 'Opening hours', 'أوقات العمل'))),
                    ],
                  );
                  if (compact) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [brand, const SizedBox(height: 30), contact]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(flex: 3, child: brand),
                      const SizedBox(width: 28),
                      SizedBox(width: 360, child: contact),
                    ],
                  );
                },
              ),
              const SizedBox(height: 34),
              const Divider(color: Color(0x33FFFFFF)),
              const SizedBox(height: 16),
              Wrap(spacing: 18, children: [
                TextButton(onPressed: () => context.push('/conditions?lang=${_language.toLowerCase()}'), child: Text(_t('Conditions de location', 'Rental conditions', 'شروط الإيجار'), style: const TextStyle(color: Color(0xFFE0C58F), fontWeight: FontWeight.w700))),
                TextButton(onPressed: () => context.push('/my-bookings'), child: Text(_t('Suivre ma demande', 'Track my request', 'تتبع طلبي'), style: const TextStyle(color: Color(0xFFE0C58F), fontWeight: FontWeight.w700))),
              ]),
              Text(_t('© AUTO LOCATION ANDALOUSS — Tous droits réservés.', '© AUTO LOCATION ANDALOUSS — All rights reserved.', '© AUTO LOCATION ANDALOUSS — جميع الحقوق محفوظة.'), style: TextStyle(color: Colors.white54, fontSize: 11)),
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


class _PreferenceMenu extends StatelessWidget {
  const _PreferenceMenu({required this.language, required this.currency, required this.onLanguageChanged, required this.onCurrencyChanged});
  final String language;
  final String currency;
  final ValueChanged<String> onLanguageChanged;
  final ValueChanged<String> onCurrencyChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: [
      PopupMenuButton<String>(
        tooltip: 'Langue',
        onSelected: onLanguageChanged,
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'FR', child: Text('🇫🇷  Français')),
          PopupMenuItem(value: 'EN', child: Text('🇬🇧  English')),
          PopupMenuItem(value: 'AR', child: Text('🇲🇦  العربية')),
        ],
        child: _PreferencePill(icon: Icons.language_rounded, value: language == 'FR' ? 'FR' : language == 'EN' ? 'EN' : 'AR'),
      ),
      PopupMenuButton<String>(
        tooltip: 'Devise',
        onSelected: onCurrencyChanged,
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'MAD', child: Text('MAD — Dirham')),
          PopupMenuItem(value: 'EUR', child: Text('EUR — Euro')),
          PopupMenuItem(value: 'USD', child: Text('USD — Dollar')),
        ],
        child: _PreferencePill(icon: Icons.currency_exchange_rounded, value: currency),
      ),
    ],
  );
}

class _PreferencePill extends StatelessWidget {
  const _PreferencePill({required this.icon, required this.value});
  final IconData icon;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30), border: Border.all(color: AppColors.border)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 16, color: AppColors.ink), const SizedBox(width: 6), Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.ink))]),
  );
}

class _BookingField extends StatelessWidget {
  const _BookingField({required this.icon, required this.label, required this.value, required this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: .30),
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Icon(icon, color: const Color(0xFF245B4B), size: 19),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: Color(0xFF718079), fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF172521), fontSize: 12, fontWeight: FontWeight.w800)),
          ])),
          if (label != 'PRISE EN CHARGE' && label != 'PICK-UP LOCATION' && label != 'مكان الاستلام') const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF718079), size: 17),
        ]),
      ),
    ),
  );
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.imageUrl,
    required this.icon,
    required this.tag,
    required this.title,
    required this.body,
    required this.accent,
  });

  final String imageUrl;
  final IconData icon;
  final String tag;
  final String title;
  final String body;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7E3DA)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F2B24),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.forest, AppColors.forestDeep],
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.landscape_outlined,
                        color: AppColors.goldLight,
                        size: 42,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent
                          ? const Color(0xFFF3EBDD)
                          : const Color(0xFFEAF1EC),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      icon,
                      color: accent
                          ? const Color(0xFFB58A4A)
                          : const Color(0xFF245B4B),
                      size: 22,
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .94),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        color: accent
                            ? const Color(0xFF8A6735)
                            : const Color(0xFF718079),
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .7,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(17, 14, 17, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF172521),
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Expanded(
                    child: Text(
                      body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF718079),
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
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
          width: 172,
          height: 78,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.directions_car_filled_rounded, color: AppColors.gold, size: 23),
          ),
        ),
        const SizedBox(width: 0),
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

class _CarCard extends StatelessWidget {
  const _CarCard({required this.name,required this.imagePath,required this.fuel,required this.transmission,required this.price,required this.perDay,required this.reserveLabel,required this.onTap,this.luggage,this.seats,this.imageUrl,this.soldOut=false,this.leftCount,this.soldOutLabel='Indisponible'});
  final String name,imagePath,fuel,transmission,price,perDay,reserveLabel;
  final String? luggage,seats,imageUrl;
  final VoidCallback onTap;
  final bool soldOut;
  final int? leftCount;
  final String soldOutLabel;
  @override
  Widget build(BuildContext context) {
    final compact=MediaQuery.sizeOf(context).width<700;
    return TweenAnimationBuilder<double>(tween:Tween(begin:.97,end:1),duration:const Duration(milliseconds:420),curve:Curves.easeOutCubic,builder:(context,v,child)=>Transform.scale(scale:v,child:child),child:Material(
      color:Colors.white,borderRadius:BorderRadius.circular(23),clipBehavior:Clip.antiAlias,
      child: InkWell(onTap:soldOut?null:onTap,child:Container(decoration:BoxDecoration(borderRadius:BorderRadius.circular(23),border:Border.all(color:const Color(0xFFE8E0D3)),boxShadow:const [BoxShadow(color:Color(0x120F2B24),blurRadius:25,offset:Offset(0,10))]),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Expanded(flex:6,child:Stack(fit:StackFit.expand,children:[
          const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFFF8F7F3),Color(0xFFECE8DF)]))),
          Positioned.fill(child:Opacity(opacity:soldOut ? 0.45 : 1,child:CarPhoto(imageUrl:imageUrl,assetPath:imagePath,padding:const EdgeInsets.fromLTRB(12,30,12,6)))),
          if(leftCount!=null&&leftCount!>0)Positioned(top:14,right:14,child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),decoration:BoxDecoration(color:leftCount==1?const Color(0xFFFFF1DC):const Color(0xFFE6F2EC),borderRadius:BorderRadius.circular(30)),child:Text(leftCount==1?'DERNIÈRE VOITURE':'$leftCount DISPONIBLES',style:TextStyle(color:leftCount==1?const Color(0xFF9A6A1E):AppColors.green,fontSize:8,letterSpacing:.8,fontWeight:FontWeight.w900)))),
          Positioned(top:14,left:14,child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),decoration:BoxDecoration(color:Colors.white.withValues(alpha:.92),borderRadius:BorderRadius.circular(30)),child:Text(soldOut?soldOutLabel.toUpperCase():'SÉLECTION ANDALOUSS',style:TextStyle(color:soldOut?const Color(0xFF9F3028):AppColors.forestDeep,fontSize:8,letterSpacing:.8,fontWeight:FontWeight.w900)))),
        ])),
        Expanded(flex:5,child:Padding(padding:EdgeInsets.fromLTRB(compact?15:19,13,compact?15:19,15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(name,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:AppColors.forestDeep,fontSize:compact?19:21,fontWeight:FontWeight.w900,letterSpacing:-.5)),
          const SizedBox(height:11),
          Wrap(spacing:7,runSpacing:7,children:[
            _CarFeatureChip(icon:Icons.local_gas_station_outlined,label:fuel),
            _CarFeatureChip(icon:Icons.settings_input_component_outlined,label:transmission),
            if(seats!=null)_CarFeatureChip(icon:Icons.airline_seat_recline_normal,label:seats!),
            if(luggage!=null)_CarFeatureChip(icon:Icons.luggage_outlined,label:luggage!),
          ]),
          const Spacer(),
          Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('À PARTIR DE',style:TextStyle(color:AppColors.muted,fontSize:8,letterSpacing:1,fontWeight:FontWeight.w900)),
              const SizedBox(height:3),
              Row(crossAxisAlignment:CrossAxisAlignment.baseline,textBaseline:TextBaseline.alphabetic,children:[Flexible(child:Text(price,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:AppColors.forestDeep,fontSize:compact?19:22,fontWeight:FontWeight.w900))),const SizedBox(width:4),Text(perDay,style:const TextStyle(color:AppColors.muted,fontSize:10))]),
            ])),
            const SizedBox(width:8),
            FilledButton(onPressed:soldOut?null:onTap,style:FilledButton.styleFrom(disabledBackgroundColor:const Color(0xFFD9D4C8),backgroundColor:AppColors.forestDeep,foregroundColor:Colors.white,elevation:0,padding:EdgeInsets.symmetric(horizontal:compact?12:17,vertical:15),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13)),textStyle:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),child:Row(mainAxisSize:MainAxisSize.min,children:[Text(soldOut?soldOutLabel:reserveLabel),if(!soldOut)...[const SizedBox(width:6),const Icon(Icons.arrow_forward_rounded,size:14)]])),
          ]),
        ]))),
      ]))),
    ));
  }
}
class _CarFeatureChip extends StatelessWidget {
  const _CarFeatureChip({required this.icon,required this.label});
  final IconData icon; final String label;
  @override Widget build(BuildContext context)=>Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:7),decoration:BoxDecoration(color:const Color(0xFFF7F5F0),borderRadius:BorderRadius.circular(9)),child:Row(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:13,color:AppColors.brassDeep),const SizedBox(width:5),Text(label,style:const TextStyle(color:AppColors.forestDeep,fontSize:10,fontWeight:FontWeight.w700))]));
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
      Expanded(child: Text(text, softWrap: true, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.45))),
    ],
  );
}
