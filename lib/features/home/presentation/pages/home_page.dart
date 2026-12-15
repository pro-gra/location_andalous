import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/car_shuttle.dart';
import '../../../../shared/widgets/responsive_grid.dart';
import '../../../../shared/widgets/reveal.dart';
import '../../../booking/presentation/pages/car_booking_page.dart';
import '../../../booking/presentation/widgets/time_slot_field.dart';
import '../../../chat/presentation/widgets/chat_widget.dart';
import '../../../fleet/data/fleet_images.dart';
import '../../../fleet/data/initial_fleet.dart';
import '../../../fleet/domain/entities/car_model.dart';
import '../../../pricing/discounts.dart';
import '../../../reviews/presentation/widgets/reviews_section.dart';
import '../../data/agency_info.dart';
import '../widgets/home_widgets.dart';
import '../widgets/price_simulator.dart';

/// Hero photograph. Drop a large landscape JPG (ideally 3840x2160) at this
/// path; until it exists the hero falls back to a forest-green gradient.
const _heroAsset = 'assets/images/hero/hero.jpeg';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _scroll = ScrollController();
  final _resultsKey = GlobalKey();
  final _bookingKey = GlobalKey();
  final _footerKey = GlobalKey();
  final _modelsKey = GlobalKey();
  final _simKey = GlobalKey();
  final _reviewsKey = GlobalKey();

  DateTime _focusedDay = DateTime.now();
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  // Free units per model for the searched dates (absent = unknown).
  Map<String, int> _stock = {};
  bool _checkingStock = false;
  bool _stockFailed = false;
  String _startTime = '10:00';
  String _endTime = '10:00';
  String _language = 'FR';
  bool _calendarExpanded = false;
  bool _hasSearched = false;
  Map<String, dynamic> _siteContent = const {};

  String _siteT(String key, String fr, String en, String ar) {
    final suffix = _language == 'FR' ? 'Fr' : _language == 'EN' ? 'En' : 'Ar';
    final v = _siteContent['$key$suffix'];
    return v is String && v.trim().isNotEmpty ? v : _t(fr, en, ar);
  }

  String _siteValue(String key, String fallback) {
    final v = _siteContent[key];
    return v is String && v.trim().isNotEmpty ? v : fallback;
  }

  String _t(String fr, String en, String ar) => switch (_language) {
        'EN' => en,
        'AR' => ar,
        _ => fr,
      };

  String _dateLabel(DateTime? date) {
    if (date == null) return _t('Choisir', 'Choose', 'اختر');
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _openUrl(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // Nothing sensible to do if the device cannot open the link.
    }
  }

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut, alignment: 0);
  }

  void _scrollTop() {
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
  }

  Future<void> _loadAvailability() async {
    final s = _rangeStart;
    final e = _rangeEnd;
    if (s == null || e == null) return;
    setState(() { _checkingStock = true; _stockFailed = false; _stock = {}; });
    try {
      final res = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('getModelAvailability')
          .call({'startDate': CarBookingPage.formatDate(s), 'endDate': CarBookingPage.formatDate(e), 'startTime': _startTime, 'endTime': _endTime});
      final raw = (res.data as Map)['availability'] as Map;
      final next = <String, int>{};
      raw.forEach((key, value) {
        final m = value as Map;
        final total = (m['total'] as num?)?.toInt() ?? 0;
        if (total > 0) next[key.toString()] = (m['free'] as num?)?.toInt() ?? 0;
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
      setState(() => _calendarExpanded = true);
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
    setState(() { _hasSearched = true; _calendarExpanded = false; });
    _loadAvailability();
    // The results are only built on the next frame, so scroll after it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(_resultsKey));
  }

  /// Opens the detail page, carrying the searched dates. `push` keeps the
  /// results (and the dates) here so the back button returns to them.
  void _openCar(String modelId) {
    final start = _rangeStart;
    final end = _rangeEnd;
    final query = (start != null && end != null)
        ? '?start=${CarBookingPage.formatDate(start)}&end=${CarBookingPage.formatDate(end)}&st=$_startTime&et=$_endTime'
        : '';
    context.push('/car/$modelId$query');
  }

  // ---------------------------------------------------------------------------
  // Page
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final fallbackModels = initialCarModels.where((model) => model.isVisible).toList();
    final width = MediaQuery.sizeOf(context).width;

    return Directionality(
      textDirection: _language == 'AR' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: AppColors.cream,
        endDrawer: _buildDrawer(),
        body: Stack(children: [
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('siteContent').doc('home').snapshots(),
            builder: (context, contentSnapshot) {
              _siteContent = contentSnapshot.data?.data() ?? const {};
              final discounts = parseDiscounts(_siteContent['discounts']);
              return SelectionArea(
                child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: StickyHeaderDelegate(height: width < 700 ? 64 : 76, child: _buildNavigation(width)),
                    ),
                    SliverToBoxAdapter(child: _buildHero(context)),
                    SliverToBoxAdapter(child: _buildTrustStrip(context)),
                    SliverToBoxAdapter(child: _buildEditorialStatement(context)),
                    if (_hasSearched) SliverToBoxAdapter(child: _liveModels(fallbackModels, (models) => _buildResults(context, models))),
                    SliverToBoxAdapter(child: Reveal(child: _liveModels(fallbackModels, (models) => _buildFleetPreview(context, models, discounts)))),
                    SliverToBoxAdapter(child: Reveal(child: _liveModels(fallbackModels, (models) => _buildSimulator(context, models, discounts)))),
                    if (_siteContent['showHowItWorks'] != false) SliverToBoxAdapter(child: Reveal(child: _buildHowItWorks(context))),
                    if (_siteContent['showServices'] != false) SliverToBoxAdapter(child: Reveal(child: _buildServices(context))),
                    if (_siteContent['showShowcase'] != false) SliverToBoxAdapter(child: Reveal(child: _buildMoroccoShowcase(context))),
                    SliverToBoxAdapter(child: Reveal(child: _buildReviews(context))),
                    if (_siteContent['showDelivery'] != false) SliverToBoxAdapter(child: Reveal(child: _buildDeliveryCoverage(context))),
                    if (_siteContent['showTrust'] != false) SliverToBoxAdapter(child: Reveal(child: _buildTrustSection(context))),
                    if (_siteContent['showFaq'] != false) SliverToBoxAdapter(child: Reveal(child: _buildFaq(context))),
                    SliverToBoxAdapter(child: _buildCallToAction(context)),
                    SliverToBoxAdapter(child: _buildFooter(context)),
                  ],
                ),
              );
            },
          ),
          ChatWidget(english: _language == 'EN'),
        ]),
      ),
    );
  }

  /// Fleet models with the prices / details edited in the admin applied.
  Widget _liveModels(List<CarModel> fallback, Widget Function(List<CarModel>) builder) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('carModels').snapshots(),
      builder: (context, snapshot) {
        // Offline, rules not deployed yet, or still loading: show the defaults.
        if (!snapshot.hasData) return builder(fallback);
        final records = {for (final doc in snapshot.data!.docs) doc.id: doc.data()};
        final live = <CarModel>[];
        for (final model in fallback) {
          final r = records[model.id];
          if (r == null) {
            live.add(model);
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
          live.add(CarModel(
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
            imageUrls: urls is List ? urls.whereType<String>().where((u) => u.trim().isNotEmpty).toList() : model.imageUrls,
            isVisible: model.isVisible,
          ));
        }
        return builder(live);
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  Widget _buildNavigation(double width) {
    final full = width >= 1120;
    final compact = width < 700;
    return Material(
      color: Colors.white,
      child: Container(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE5E5E5)))),
        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 30),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1220),
            child: Row(children: [
              InkWell(onTap: _scrollTop, child: _BrandMark(height: compact ? 44 : 54)),
              const Spacer(),
              if (full) ...[
                _NavLink(label: _t('Accueil', 'Home', 'الرئيسية'), onTap: _scrollTop),
                _NavLink(label: _t('Nos voitures', 'Our cars', 'سياراتنا'), onTap: () => _scrollTo(_modelsKey)),
                _NavLink(label: _t('Simulateur', 'Price estimator', 'حاسبة السعر'), onTap: () => _scrollTo(_simKey)),
                _NavLink(label: _t('Avis', 'Reviews', 'التقييمات'), onTap: () => _scrollTo(_reviewsKey)),
                _NavLink(label: _t('Contact', 'Contact', 'اتصل بنا'), onTap: () => _scrollTo(_footerKey)),
                const SizedBox(width: 18),
                _languagePill(),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () => context.go('/my-bookings'),
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  label: Text(_t('Mes réservations', 'My bookings', 'حجوزاتي')),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: const BorderSide(color: AppColors.border), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15), shape: const StadiumBorder()),
                ),
                const SizedBox(width: 10),
                _ctaButton(),
              ] else ...[
                _languagePill(),
                if (width >= 520) ...[const SizedBox(width: 10), _ctaButton()],
                const SizedBox(width: 4),
                IconButton(
                  tooltip: _t('Menu', 'Menu', 'القائمة'),
                  onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
                  icon: const Icon(Icons.menu_rounded, color: AppColors.ink, size: 28),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _ctaButton() => FilledButton.icon(
        onPressed: () => _scrollTo(_bookingKey),
        icon: const Icon(Icons.search_rounded, size: 17),
        label: Text(_t('Réserver', 'Book now', 'احجز الآن')),
        style: FilledButton.styleFrom(backgroundColor: AppColors.brass, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15), shape: const StadiumBorder(), textStyle: const TextStyle(fontWeight: FontWeight.w800)),
      );

  Widget _languagePill() => PopupMenuButton<String>(
        tooltip: _t('Langue', 'Language', 'اللغة'),
        onSelected: (value) => setState(() => _language = value),
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'FR', child: Text('🇫🇷  Français')),
          PopupMenuItem(value: 'EN', child: Text('🇬🇧  English')),
          PopupMenuItem(value: 'AR', child: Text('🇲🇦  العربية')),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30), border: Border.all(color: AppColors.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.language_rounded, size: 17, color: AppColors.ink),
            const SizedBox(width: 6),
            Text(_language, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink)),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: AppColors.muted),
          ]),
        ),
      );

  Widget _buildDrawer() {
    void go(VoidCallback action) {
      Navigator.of(context).pop();
      Future.delayed(const Duration(milliseconds: 280), () {
        if (mounted) action();
      });
    }

    Widget item(IconData icon, String label, VoidCallback action) => ListTile(
          leading: Icon(icon, color: AppColors.green),
          title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
          onTap: () => go(action),
        );

    return Drawer(
      backgroundColor: AppColors.cream,
      child: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(8, 12, 8, 24), children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 14), child: Align(alignment: AlignmentDirectional.centerStart, child: _BrandMark(height: 50))),
          const Divider(height: 1),
          item(Icons.search_rounded, _t('Trouver une voiture', 'Find a car', 'ابحث عن سيارة'), () => _scrollTo(_bookingKey)),
          item(Icons.directions_car_outlined, _t('Nos voitures', 'Our cars', 'سياراتنا'), () => _scrollTo(_modelsKey)),
          item(Icons.calculate_outlined, _t('Simulateur de prix', 'Price estimator', 'حاسبة السعر'), () => _scrollTo(_simKey)),
          item(Icons.star_outline_rounded, _t('Avis clients', 'Reviews', 'التقييمات'), () => _scrollTo(_reviewsKey)),
          item(Icons.receipt_long_outlined, _t('Mes réservations', 'My bookings', 'حجوزاتي'), () => context.go('/my-bookings')),
          item(Icons.description_outlined, _t('Conditions de location', 'Rental conditions', 'شروط الإيجار'), () => context.push('/conditions?lang=${_language.toLowerCase()}')),
          item(Icons.place_outlined, _t('Contact', 'Contact', 'اتصل بنا'), () => _scrollTo(_footerKey)),
          const Divider(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              for (final l in const ['FR', 'EN', 'AR'])
                ChoiceChip(
                  label: Text(l),
                  selected: _language == l,
                  selectedColor: AppColors.forest,
                  labelStyle: TextStyle(color: _language == l ? Colors.white : AppColors.ink, fontWeight: FontWeight.w800),
                  showCheckmark: false,
                  onSelected: (_) {
                    setState(() => _language = l);
                    Navigator.of(context).pop();
                  },
                ),
            ]),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _openUrl('tel:$agencyTel1'),
                  icon: const Icon(Icons.phone_rounded, size: 18),
                  label: Text(_t('Appeler l’agence', 'Call the agency', 'اتصل بالوكالة')),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.forest, padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _openUrl('https://wa.me/$agencyWhatsapp'),
                  icon: const Icon(Icons.chat_rounded, size: 18),
                  label: const Text('WhatsApp'),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FAF5A), padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Hero + search
  // ---------------------------------------------------------------------------

  Widget _buildHero(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final heroUrl = _siteContent['heroImageUrl'];
    final fallback = const DecoratedBox(decoration: BoxDecoration(color: Color(0xFF171717)));
    Widget asset() => Image.asset(_heroAsset, fit: BoxFit.cover, alignment: const Alignment(0, 0.35), filterQuality: FilterQuality.high, errorBuilder: (_, __, ___) => fallback);

    return Stack(children: [
      Positioned.fill(
        child: (heroUrl is String && heroUrl.trim().isNotEmpty)
            ? Image.network(
                heroUrl,
                fit: BoxFit.cover,
                alignment: const Alignment(0, 0.35),
                filterQuality: FilterQuality.high,
                // Firebase Storage URLs can fail in Flutter Web's canvas renderer
                // (cross-origin); a native browser image element avoids that.
                webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                errorBuilder: (_, __, ___) => asset(),
              )
            : asset(),
      ),
      // Forest-tinted overlay keeps the title and the search panel readable.
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x66000000), Color(0x22000000), Color(0xC9000000)], stops: [0, 0.45, 1]),
          ),
        ),
      ),
      Container(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 32, compact ? 36 : 64, compact ? 16 : 32, compact ? 30 : 48),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1220),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(30), border: Border.all(color: AppColors.goldLight.withValues(alpha: 0.6))),
                child: Text(_t('MOHAMMEDIA  ·  MAROC', 'MOHAMMEDIA  ·  MOROCCO', 'المحمدية  ·  المغرب'), style: TextStyle(color: AppColors.goldLight, fontSize: 10.5, letterSpacing: tracking(context, 2), fontWeight: FontWeight.w800)),
              ),
              SizedBox(height: compact ? 18 : 24),
              Text(
                _siteT('heroTitle', 'Louez une voiture au Maroc.\nSimple et fiable.', 'Rent a car in Morocco.\nSimple and reliable.', 'استأجر سيارة في المغرب.\nبكل سهولة وثقة.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: compact ? 42 : 78, height: 0.98, letterSpacing: tracking(context, compact ? -1.2 : -3.4), fontWeight: FontWeight.w900, shadows: const [Shadow(color: Color(0x66000000), blurRadius: 22, offset: Offset(0, 5))]),
              ),
              SizedBox(height: compact ? 12 : 18),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: Text(
                  _siteT('heroSubtitle', 'Choisissez vos dates et trouvez la voiture idéale pour découvrir le Maroc.', 'Choose your dates and find the right car to discover Morocco.', 'اختر تواريخك واعثر على السيارة المناسبة لاكتشاف المغرب.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: compact ? 14 : 17, height: 1.6, fontWeight: FontWeight.w500),
                ),
              ),
              SizedBox(height: compact ? 26 : 40),
              _buildBookingPanel(),
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _buildBookingPanel() {
    final compact = MediaQuery.sizeOf(context).width < 900;
    final label = Text(_t('ORGANISEZ VOTRE LOCATION', 'PLAN YOUR RENTAL', 'خطط لرحلتك'), style: TextStyle(color: const Color(0xFF555555), fontSize: 10, letterSpacing: tracking(context, 1.6), fontWeight: FontWeight.w900));

    final place = BookingField(icon: Icons.location_on_outlined, label: _t('LIEU DE PRISE EN CHARGE', 'PICK-UP LOCATION', 'مكان الاستلام'), value: 'Mohammedia', showArrow: false, onTap: () {});
    void toggleCalendar() => setState(() => _calendarExpanded = !_calendarExpanded);
    final startDate = BookingField(icon: Icons.calendar_month_outlined, label: _t('DÉPART', 'PICK-UP', 'الاستلام'), value: _dateLabel(_rangeStart), placeholder: _rangeStart == null, showArrow: !compact, onTap: toggleCalendar);
    final endDate = BookingField(icon: Icons.calendar_month_outlined, label: _t('RETOUR', 'RETURN', 'الإرجاع'), value: _dateLabel(_rangeEnd), placeholder: _rangeEnd == null, showArrow: !compact, onTap: toggleCalendar);
    final startTime = TimeSlotField(label: compact ? _t('HEURE', 'TIME', 'الساعة') : _t('HEURE DÉPART', 'PICK-UP TIME', 'ساعة الاستلام'), value: _startTime, onChanged: (v) => setState(() { _startTime = v; _hasSearched = false; }));
    final endTime = TimeSlotField(label: compact ? _t('HEURE', 'TIME', 'الساعة') : _t('HEURE RETOUR (max 19h)', 'RETURN TIME (by 7pm)', 'ساعة الإرجاع (حتى 7 م)'), slots: kReturnSlots, value: _endTime, onChanged: (v) => setState(() { _endTime = v; _hasSearched = false; }));

    final Widget fields;
    if (compact) {
      // Phone / tablet: date + hour side by side, one pair per line.
      fields = Column(children: [
        place,
        const SizedBox(height: 9),
        Row(children: [Expanded(flex: 6, child: startDate), const SizedBox(width: 8), Expanded(flex: 4, child: startTime)]),
        const SizedBox(height: 9),
        Row(children: [Expanded(flex: 6, child: endDate), const SizedBox(width: 8), Expanded(flex: 4, child: endTime)]),
        const SizedBox(height: 8),
        Align(alignment: AlignmentDirectional.centerStart, child: Text(_t('Retour possible jusqu’à 19h00.', 'Returns accepted until 7pm.', 'الإرجاع ممكن حتى الساعة 7 مساءً.'), style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 11))),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: _searchButton()),
      ]);
    } else {
      fields = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(flex: 13, child: place),
        const SizedBox(width: 10),
        Expanded(flex: 12, child: startDate),
        const SizedBox(width: 8),
        Expanded(flex: 9, child: startTime),
        const SizedBox(width: 10),
        Expanded(flex: 12, child: endDate),
        const SizedBox(width: 8),
        Expanded(flex: 10, child: endTime),
        const SizedBox(width: 12),
        _searchButton(),
      ]);
    }

    return Container(
      key: _bookingKey,
      padding: EdgeInsets.all(compact ? 14 : 18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 35, offset: Offset(0, 14))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(left: 4, right: 4, bottom: 12), child: label),
        fields,
        if (_calendarExpanded) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: TableCalendar(
              firstDay: DateTime.now(),
              lastDay: DateTime.now().add(const Duration(days: 730)),
              focusedDay: _focusedDay,
              calendarFormat: CalendarFormat.month,
              rowHeight: compact ? 38 : 34,
              daysOfWeekHeight: 24,
              sixWeekMonthsEnforced: false,
              startingDayOfWeek: StartingDayOfWeek.monday,
              rangeSelectionMode: RangeSelectionMode.toggledOn,
              rangeStartDay: _rangeStart,
              rangeEndDay: _rangeEnd,
              availableCalendarFormats: {CalendarFormat.month: _t('Mois', 'Month', 'الشهر')},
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
                defaultTextStyle: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w500),
                weekendTextStyle: const TextStyle(color: AppColors.ink, fontSize: 13),
                todayDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.gold, width: 1.5)),
                todayTextStyle: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800),
                selectedDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                rangeStartDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                rangeEndDecoration: const BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
                withinRangeDecoration: const BoxDecoration(color: Color(0xFFF3EBD9), shape: BoxShape.circle),
                rangeHighlightColor: const Color(0xFFF3EBD9),
                withinRangeTextStyle: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700),
                selectedTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                rangeStartTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                rangeEndTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              ),
              onRangeSelected: (start, end, focusedDay) => setState(() {
                _rangeStart = start;
                _rangeEnd = end;
                _focusedDay = focusedDay;
                _hasSearched = false;
              }),
              onPageChanged: (focusedDay) => _focusedDay = focusedDay,
            ),
          ),
        ],
      ]),
    );
  }

  Widget _searchButton() => FilledButton.icon(
        onPressed: _findCar,
        icon: const Icon(Icons.search_rounded, size: 19),
        label: Text(_t('Voir les voitures', 'Find cars', 'اعثر على سيارة')),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF111111),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        ),
      );

  Widget _buildTrustStrip(BuildContext context) {
    final items = [
      (Icons.local_shipping_outlined, _t('Livraison gratuite', 'Free delivery', 'توصيل مجاني'), _t('à Mohammedia', 'in Mohammedia', 'في المحمدية')),
      (Icons.payments_outlined, _t('À partir de 200 MAD', 'From 200 MAD', 'ابتداءً من 200 درهم'), _t('par jour', 'per day', 'لكل يوم')),
      (Icons.verified_outlined, _t('Confirmation rapide', 'Quick confirmation', 'تأكيد سريع'), _t('par notre équipe', 'by our team', 'من فريقنا')),
      (Icons.support_agent_rounded, _t('Une équipe à l’écoute', 'Friendly support', 'فريق في خدمتك'), _t('chat et WhatsApp', 'chat and WhatsApp', 'دردشة وواتساب')),
    ];
    return Container(
      color: Colors.white,
      padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 700 ? 16 : 32, vertical: 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: ResponsiveGrid(
            minTileWidth: 150,
            maxColumns: 4,
            spacing: 14,
            children: [
              for (final item in items)
                Row(children: [
                  Container(width: 42, height: 42, decoration: BoxDecoration(color: AppColors.brassSoft, borderRadius: BorderRadius.circular(13)), child: Icon(item.$1, color: AppColors.brassDeep, size: 21)),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(item.$2, style: const TextStyle(color: AppColors.forestDeep, fontSize: 13, fontWeight: FontWeight.w800, height: 1.25)),
                      Text(item.$3, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3)),
                    ]),
                  ),
                ]),
            ],
          ),
        ),
      ),
    );
  }


  /// Editorial brand statement. Visual-only; booking state and fleet data stay unchanged.
  Widget _buildEditorialStatement(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    return Container(
      width: double.infinity,
      color: const Color(0xFF111111),
      padding: EdgeInsets.symmetric(horizontal: compact ? 22 : 48, vertical: compact ? 58 : 92),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 34, height: 1, color: Colors.white70),
              const SizedBox(width: 12),
              Text(_t('L’ESPRIT ANDALOUSS', 'THE ANDALOUSS SPIRIT', 'روح الأندلس'),
                style: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 10, letterSpacing: 2.2, fontWeight: FontWeight.w800)),
            ]),
            SizedBox(height: compact ? 28 : 42),
            Text(_t('La liberté commence\\npar la route.', 'Freedom begins\\nwith the open road.', 'تبدأ الحرية\\nعلى الطريق.'),
              style: TextStyle(color: Colors.white, fontSize: compact ? 43 : 76, height: 0.98,
                letterSpacing: tracking(context, compact ? -1.5 : -3.2), fontWeight: FontWeight.w900)),
            SizedBox(height: compact ? 22 : 30),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(_t(
                'Une expérience de location pensée pour aller à l’essentiel : des voitures soigneusement préparées, des conditions claires et une équipe à vos côtés.',
                'A car-rental experience designed around what matters: carefully prepared vehicles, clear terms and a real team by your side.',
                'تجربة تأجير تركز على ما يهم: سيارات مجهزة بعناية، شروط واضحة وفريق يرافقك.'),
                style: const TextStyle(color: Color(0xFFB8B8B8), fontSize: 15, height: 1.8)),
            ),
            SizedBox(height: compact ? 38 : 58),
            Container(height: 1, color: const Color(0xFF454545)),
            const SizedBox(height: 24),
            Wrap(spacing: compact ? 28 : 70, runSpacing: 24, children: [
              _editorialStat('01', _t('Choisissez vos dates', 'Choose your dates', 'اختر تواريخك')),
              _editorialStat('02', _t('Trouvez votre voiture', 'Find your car', 'اعثر على سيارتك')),
              _editorialStat('03', _t('Prenez la route', 'Hit the road', 'انطلق في الطريق')),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _editorialStat(String number, String label) => SizedBox(
    width: 220,
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(number, style: const TextStyle(color: Color(0xFF888888), fontSize: 12, fontWeight: FontWeight.w800)),
      const SizedBox(width: 14),
      Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700, height: 1.4))),
    ]),
  );

  // ---------------------------------------------------------------------------
  // Cars
  // ---------------------------------------------------------------------------

  CarCard _carCard(CarModel model, {bool withStock = false}) {
    final rate = (model.dailyRateMad == null || model.dailyRateMad! < 200) ? 200 : model.dailyRateMad!;
    final stock = withStock ? _stock[model.id] : null;
    return CarCard(
      name: model.name,
      imagePath: FleetImages.forModel(model.id) ?? '',
      // Keep the Logan's original transparent product cut-out, like the other fleet cards.
      imageUrl: model.id == 'dacia-logan' || model.imageUrls.isEmpty ? null : model.imageUrls.first,
      fuel: model.fuel ?? _t('Selon véhicule', 'Vehicle dependent', 'حسب السيارة'),
      transmission: model.transmission ?? _t('Selon véhicule', 'Vehicle dependent', 'حسب السيارة'),
      luggage: model.luggage == null ? null : '${model.luggage} ${_t('valises', 'bags', 'حقائب')}',
      seats: model.seats == null ? null : '${model.seats} ${_t('places', 'seats', 'مقاعد')}',
      price: '${rate.toStringAsFixed(0)} MAD',
      perDay: _t('/ jour', '/ day', '/ يوم'),
      fromLabel: _t('À PARTIR DE', 'FROM', 'ابتداءً من'),
      reserveLabel: _t('Réserver', 'Reserve', 'احجز'),
      soldOut: withStock && (_stock[model.id] ?? 1) < 1,
      leftCount: stock,
      soldOutLabel: _t('Indisponible', 'Unavailable', 'غير متوفرة'),
      badgeLabel: _t('SÉLECTION ANDALOUSS', 'ANDALOUSS SELECTION', 'اختيار الأندلس'),
      lastLabel: _t('DERNIÈRE VOITURE', 'LAST CAR', 'آخر سيارة'),
      availableLabel: _t('DISPONIBLES', 'AVAILABLE', 'متوفرة'),
      onTap: () => _openCar(model.id),
    );
  }

  /// Always-visible fleet showcase.
  Widget _buildFleetPreview(BuildContext context, List<CarModel> models, List<Discount> discounts) {
    return SectionShell(
      key: _modelsKey,
      color: AppColors.cream,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          eyebrow: _t('NOTRE FLOTTE', 'OUR FLEET', 'أسطولنا'),
          title: _t('Des voitures pour chaque trajet', 'A car for every journey', 'سيارة لكل رحلة'),
          subtitle: _t('Choisissez un modèle pour voir ses détails. Pour connaître les disponibilités, indiquez vos dates en haut de la page.', 'Pick a model to see its details. To check availability, enter your dates at the top of the page.', 'اختر طرازاً لعرض تفاصيله. للتحقق من التوفر، أدخل تواريخك في أعلى الصفحة.'),
        ),
        ResponsiveGrid(minTileWidth: 330, children: [for (final m in models) _carCard(m)]),
      ]),
    );
  }

  /// Cars really free for the searched dates and hours.
  Widget _buildResults(BuildContext context, List<CarModel> allModels) {
    // If the check could not run, show everything (the server still refuses a
    // sold-out car when the request is sent).
    final models = _checkingStock ? <CarModel>[] : allModels.where((m) => _stockFailed || (_stock[m.id] ?? 1) > 0).toList();
    final freeCount = models.length;
    final start = _rangeStart;
    final end = _rangeEnd;
    final period = (start != null && end != null)
        ? _t('Du ${_dateLabel(start)} au ${_dateLabel(end)}', 'From ${_dateLabel(start)} to ${_dateLabel(end)}', 'من ${_dateLabel(start)} إلى ${_dateLabel(end)}')
        : '';
    final status = _stockFailed
        ? _t('Disponibilités non vérifiées (service indisponible). Réessayez ou contactez l’agence.', 'Availability could not be checked. Try again or contact the agency.', 'تعذر التحقق من التوفر. أعد المحاولة أو اتصل بالوكالة.')
        : freeCount == 0 && _stock.isNotEmpty
            ? _t('Aucune voiture libre sur ces dates. Essayez d’autres dates.', 'No car is free on these dates. Try other dates.', 'لا توجد سيارة متوفرة في هذه التواريخ. جرّب تواريخ أخرى.')
            : _t('$freeCount modèle${freeCount > 1 ? 's' : ''} disponible${freeCount > 1 ? 's' : ''} sur ces dates. Touchez une voiture pour voir ses détails.', '$freeCount model${freeCount > 1 ? 's' : ''} available on these dates. Tap a car to see its details.', '$freeCount طرازات متوفرة في هذه التواريخ. اضغط على سيارة لعرض تفاصيلها.');

    return SectionShell(
      key: _resultsKey,
      color: AppColors.stone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(eyebrow: _t('VOITURES DISPONIBLES', 'AVAILABLE CARS', 'السيارات المتوفرة'), title: _t('Choisissez votre voiture', 'Choose your car', 'اختر سيارتك')),
        Transform.translate(
          offset: const Offset(0, -18),
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (period.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: AppColors.brassSoft, borderRadius: BorderRadius.circular(30)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.event_outlined, size: 15, color: AppColors.brassDeep),
                  const SizedBox(width: 6),
                  Text('$period · $_startTime → $_endTime', style: const TextStyle(color: AppColors.brassDeep, fontSize: 12, fontWeight: FontWeight.w800)),
                ]),
              ),
            if (!_checkingStock) Text(status, style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.5)),
          ]),
        ),
        const SizedBox(height: 14),
        if (_checkingStock)
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: const CarShuttle()))
        else
          ResponsiveGrid(minTileWidth: 330, children: [for (final m in models) _carCard(m, withStock: true)]),
      ]),
    );
  }

  // ---------------------------------------------------------------------------
  // Price simulator + discounts
  // ---------------------------------------------------------------------------

  Widget _buildSimulator(BuildContext context, List<CarModel> models, List<Discount> discounts) {
    return SectionShell(
      key: _simKey,
      color: AppColors.stone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          eyebrow: _t('SIMULATEUR DE PRIX', 'PRICE ESTIMATOR', 'حاسبة السعر'),
          title: _t('Estimez votre location en 10 secondes', 'Estimate your rental in 10 seconds', 'قدّر سعر إيجارك في 10 ثوانٍ'),
          subtitle: _t('Choisissez une voiture et le nombre de jours : le tarif s’affiche immédiatement, remises longue durée comprises.', 'Pick a car and the number of days: the price shows instantly, long-rental discounts included.', 'اختر سيارة وعدد الأيام ليظهر السعر فوراً مع خصومات الإيجار الطويل.'),
        ),
        if (discounts.isNotEmpty) ...[
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final d in discounts)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: AppColors.forestDeep, borderRadius: BorderRadius.circular(30)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.local_offer_outlined, color: AppColors.goldLight, size: 16),
                  const SizedBox(width: 8),
                  Text(_t('${d.minDays} jours et + : −${formatPercent(d.percent)} %', '${d.minDays} days or more: −${formatPercent(d.percent)}%', '${d.minDays} أيام أو أكثر: −${formatPercent(d.percent)}٪'), style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                ]),
              ),
          ]),
          const SizedBox(height: 22),
        ],
        PriceSimulator(models: models, discounts: discounts, t: _t),
      ]),
    );
  }

  // ---------------------------------------------------------------------------
  // Content sections
  // ---------------------------------------------------------------------------

  Widget _buildHowItWorks(BuildContext context) {
    return SectionShell(
      color: AppColors.cream,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          eyebrow: _t('COMMENT ÇA MARCHE', 'HOW IT WORKS', 'كيف تتم العملية'),
          title: _t('Votre location, en trois étapes.', 'Your rental in three simple steps.', 'استئجار سيارتك في ثلاث خطوات.'),
          subtitle: _t('Un parcours clair, de la recherche à la confirmation.', 'A clear journey, from your search to booking confirmation.', 'خطوات واضحة من البحث حتى تأكيد الحجز.'),
        ),
        ResponsiveGrid(minTileWidth: 280, equalHeight: true, children: [
          InfoCard(icon: Icons.calendar_month_rounded, number: '01', title: _t('Choisissez vos dates', 'Choose your dates', 'اختر تواريخك'), body: _t('Indiquez vos dates de départ et de retour dans le calendrier.', 'Set your pick-up and return dates in the calendar.', 'حدد تاريخ الاستلام والإرجاع في التقويم.')),
          InfoCard(icon: Icons.directions_car_filled_rounded, number: '02', title: _t('Sélectionnez un modèle', 'Choose a model', 'اختر السيارة'), body: _t('Comparez nos modèles et consultez les détails de chaque voiture.', 'Explore our models and review each car’s details.', 'تصفح سياراتنا واطلع على تفاصيل كل سيارة.')),
          InfoCard(icon: Icons.verified_outlined, number: '03', title: _t('Confirmez votre demande', 'Confirm your request', 'أكد طلبك'), body: _t('Envoyez votre demande. La réservation est confirmée après validation par notre équipe.', 'Send your request. Your booking is confirmed after our team reviews it.', 'أرسل طلبك. يتم تأكيد الحجز بعد مراجعته من فريقنا.')),
        ]),
      ]),
    );
  }

  Widget _buildServices(BuildContext context) {
    return SectionShell(
      color: AppColors.stone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          eyebrow: _t('NOS SERVICES', 'OUR SERVICES', 'خدماتنا'),
          title: _siteT('servicesTitle', 'La location, en toute simplicité.', 'Car rental, made simple.', 'تأجير السيارات بكل سهولة.'),
          subtitle: _siteT('servicesSubtitle', 'Choisissez votre mode de livraison. Nous nous occupons du reste.', 'Choose your delivery option. We will take care of the rest.', 'اختر طريقة استلام السيارة، وسنتكفل بالباقي.'),
        ),
        ResponsiveGrid(minTileWidth: 320, equalHeight: true, children: [
          ImageCard(imageUrl: 'https://images.unsplash.com/photo-1500375592092-40eb2168fd21?auto=format&fit=crop&w=1000&q=85', icon: Icons.local_shipping_outlined, tag: _t('GRATUIT', 'FREE', 'مجاني'), title: _t('Mohammedia', 'Mohammedia', 'المحمدية'), body: _t('Livraison gratuite à Mohammedia.', 'Free delivery in Mohammedia.', 'توصيل مجاني في المحمدية.'), accent: true),
          ImageCard(imageUrl: 'https://images.unsplash.com/photo-1436491865332-7a61a109cc05?auto=format&fit=crop&w=1000&q=85', icon: Icons.flight_takeoff_rounded, tag: _t('SERVICE PAYANT', 'PAID SERVICE', 'خدمة مدفوعة'), title: _t('Transfert aéroport', 'Airport transfer', 'خدمة المطار'), body: _t('Prise en charge ou retour à l’aéroport Mohammed V, sur demande.', 'Pick-up or drop-off at Mohammed V Airport, on request.', 'استلام أو إرجاع السيارة في مطار محمد الخامس عند الطلب.')),
          ImageCard(imageUrl: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1000&q=85', icon: Icons.location_on_outlined, tag: _t('HORS ZONE GRATUITE', 'OUTSIDE FREE ZONE', 'خارج النطاق المجاني'), title: _t('Autres lieux sur demande', 'Other locations on request', 'مناطق أخرى عند الطلب'), body: _t('Pour les villes hors de notre zone de livraison gratuite, contactez-nous. Des frais peuvent s’appliquer selon la distance.', 'For locations outside our free delivery area, contact us. Additional fees may apply depending on distance.', 'للمناطق خارج نطاق التوصيل المجاني، يرجى التواصل معنا. قد تُطبق رسوم حسب المسافة.')),
        ]),
      ]),
    );
  }

  Widget _buildMoroccoShowcase(BuildContext context) {
    return SectionShell(
      color: AppColors.cream,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          eyebrow: _t('INSPIREZ-VOUS', 'GET INSPIRED', 'استلهم رحلتك'),
          title: _siteT('showcaseTitle', 'Le Maroc se découvre aussi sur la route.', 'Discover more of Morocco along the way.', 'اكتشف المزيد من المغرب على الطريق.'),
          subtitle: _siteT('showcaseSubtitle', 'Des escapades côtières aux villes historiques, trouvez l’inspiration pour votre prochain voyage.', 'From coastal escapes to historic cities, find inspiration for your next journey.', 'من الرحلات الساحلية إلى المدن التاريخية، استلهم وجهتك القادمة.'),
        ),
        ResponsiveGrid(minTileWidth: 320, equalHeight: true, children: [
          ImageCard(imageUrl: 'https://images.unsplash.com/photo-1539020140153-e479b8c22e70?auto=format&fit=crop&w=1100&q=85', tag: _t('VILLES & CULTURE', 'CITIES & CULTURE', 'المدن والثقافة'), title: _t('Des ruelles pleines de vie', 'Streets full of life', 'أزقة تنبض بالحياة'), body: _t('Prenez le temps de découvrir les médinas, les marchés et les adresses qui donnent au Maroc son caractère.', 'Take time to explore the medinas, markets and local places that give Morocco its character.', 'اكتشف المدن العتيقة والأسواق والأماكن التي تمنح المغرب طابعه الخاص.')),
          ImageCard(imageUrl: 'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1100&q=85', tag: _t('GRANDS ESPACES', 'OPEN LANDSCAPES', 'الطبيعة الواسعة'), title: _t('La route est à vous', 'The road is yours', 'الطريق ينتظرك'), body: _t('Des paysages changeants, des haltes spontanées et la liberté de voyager à votre rythme.', 'Changing landscapes, spontaneous stops and the freedom to travel at your own pace.', 'مناظر متغيرة ومحطات عفوية وحرية السفر بإيقاعك الخاص.')),
          ImageCard(imageUrl: 'https://images.unsplash.com/photo-1518548419970-58e3b4079ab2?auto=format&fit=crop&w=1100&q=85', tag: _t('ESCAPADES', 'GETAWAYS', 'رحلات قصيرة'), title: _t('Chaque trajet devient un souvenir', 'Make every drive a memory', 'اجعل كل رحلة ذكرى'), body: _t('Que ce soit pour un week-end ou un long séjour, partez confortablement depuis Mohammedia.', 'Whether it is a weekend away or a longer stay, set off comfortably from Mohammedia.', 'سواء لعطلة نهاية الأسبوع أو إقامة أطول، انطلق براحة من المحمدية.')),
        ]),
      ]),
    );
  }

  Widget _buildReviews(BuildContext context) {
    return SectionShell(
      key: _reviewsKey,
      color: AppColors.stone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          eyebrow: _t('AVIS CLIENTS', 'CUSTOMER REVIEWS', 'آراء العملاء'),
          title: _t('Ils ont roulé avec nous', 'They drove with us', 'جرّبوا خدمتنا'),
          subtitle: _t('Seuls les clients ayant terminé une location peuvent publier un avis.', 'Only customers who completed a rental can post a review.', 'يمكن فقط للعملاء الذين أنهوا إيجاراً نشر تقييم.'),
        ),
        ReviewsSection(t: _t),
      ]),
    );
  }

  Widget _buildDeliveryCoverage(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 860;
    final coverage = Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 22 : 34),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF245B4B), Color(0xFF102B25)])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.location_on_outlined, color: AppColors.goldLight, size: 28),
        const SizedBox(height: 16),
        Text(_t('Livraison gratuite à Mohammedia', 'Free delivery in Mohammedia', 'توصيل مجاني في المحمدية'), style: const TextStyle(color: Colors.white, fontSize: 21, height: 1.25, fontWeight: FontWeight.w900)),
        const SizedBox(height: 18),
        Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .09), borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.white24)), child: const Text('Mohammedia', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700))),
        const SizedBox(height: 22),
        const Divider(color: Colors.white24),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.flight_takeoff_rounded, color: AppColors.goldLight, size: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_t('Aéroport Mohammed V', 'Mohammed V Airport', 'مطار محمد الخامس'), style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(_t('Service de prise en charge et de retour payant, sur demande.', 'Paid pick-up and drop-off service available on request.', 'خدمة استلام وإرجاع مدفوعة عند الطلب.'), style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13, height: 1.5)),
            ]),
          ),
        ]),
      ]),
    );
    final intro = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(
        eyebrow: _t('À VOTRE SERVICE', 'AT YOUR SERVICE', 'في خدمتكم'),
        title: _t('La bonne voiture, au bon endroit.', 'The right car, where you need it.', 'السيارة المناسبة، في المكان المناسب.'),
        subtitle: _t('Nous facilitons votre départ avec des options de livraison adaptées à votre destination.', 'We make getting on the road easier with delivery options suited to your destination.', 'نسهل انطلاقك بخيارات توصيل تناسب وجهتك.'),
      ),
      Row(children: [
        const Icon(Icons.support_agent_rounded, color: AppColors.brass, size: 21),
        const SizedBox(width: 10),
        Expanded(child: Text(_t('Un besoin particulier ? Contactez notre équipe.', 'Have a special request? Contact our team.', 'هل لديك طلب خاص؟ تواصل مع فريقنا.'), style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700))),
      ]),
    ]);
    return SectionShell(
      color: AppColors.cream,
      child: compact
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [intro, const SizedBox(height: 8), coverage])
          : Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(child: intro), const SizedBox(width: 56), Expanded(child: coverage)]),
    );
  }

  Widget _buildTrustSection(BuildContext context) {
    return SectionShell(
      color: AppColors.stone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(eyebrow: _t('VOTRE TRANQUILLITÉ, NOTRE PRIORITÉ', 'YOUR PEACE OF MIND, OUR PRIORITY', 'راحتك وطمأنينتك أولويتنا'), title: _siteT('trustTitle', 'Louez en toute confiance.', 'Rent with confidence.', 'استأجر بكل ثقة.')),
        ResponsiveGrid(minTileWidth: 280, equalHeight: true, children: [
          InfoCard(icon: Icons.verified_user_outlined, title: _t('Confiance & transparence', 'Trust & transparency', 'الثقة والشفافية'), body: _t('Des informations claires à chaque étape de votre location.', 'Clear information at every step of your rental.', 'معلومات واضحة في كل مرحلة من مراحل الإيجار.')),
          InfoCard(icon: Icons.support_agent_rounded, title: _t('À votre écoute', 'Here to help', 'في خدمتكم'), body: _t('Une équipe disponible pour vous accompagner.', 'Our team is available to assist you.', 'فريقنا رهن إشارتكم لمساعدتكم.')),
          InfoCard(icon: Icons.directions_car_filled_outlined, title: _t('Des véhicules suivis', 'Well-maintained cars', 'سيارات تتم صيانتها'), body: _t('Une flotte préparée pour prendre la route sereinement.', 'A fleet prepared for a smooth journey.', 'أسطول سيارات جاهز لرحلة مريحة وآمنة.')),
        ]),
      ]),
    );
  }

  Widget _buildFaq(BuildContext context) {
    final questions = [
      (_t('Comment réserver une voiture ?', 'How do I book a car?', 'كيف أحجز سيارة؟'), _t('Choisissez vos dates, consultez les modèles proposés puis envoyez votre demande de réservation. Notre équipe vous confirme la disponibilité et les détails.', 'Choose your dates, review the models shown, then send a booking request. Our team will confirm availability and the details.', 'اختر التواريخ، ثم تصفح السيارات وأرسل طلب الحجز. سيؤكد فريقنا التوفر والتفاصيل.')),
      (_t('Ma réservation est-elle confirmée immédiatement ?', 'Is my booking confirmed immediately?', 'هل يتم تأكيد الحجز فوراً؟'), _t('Non. Votre demande doit être vérifiée par notre équipe. La réservation est confirmée uniquement après validation.', 'No. Your request must be reviewed by our team. The booking is confirmed only after approval.', 'لا. يجب مراجعة طلبك من فريقنا، ولا يتم تأكيد الحجز إلا بعد الموافقة.')),
      (_t('Où la livraison est-elle gratuite ?', 'Where is delivery free?', 'أين يتوفر التوصيل المجاني؟'), _t('La livraison est gratuite à Mohammedia uniquement. Pour les autres lieux, contactez-nous : des frais peuvent s’appliquer selon la distance.', 'Delivery is free in Mohammedia only. For other places, contact us: fees may apply depending on distance.', 'التوصيل مجاني في المحمدية فقط. للأماكن الأخرى تواصل معنا: قد تُطبق رسوم حسب المسافة.')),
      (_t('Proposez-vous une livraison à l’aéroport ?', 'Do you offer airport delivery?', 'هل توفرون التوصيل إلى المطار؟'), _t('Oui. La prise en charge ou le retour à l’aéroport Mohammed V est proposé comme service payant, sur demande.', 'Yes. Pick-up or drop-off at Mohammed V Airport is available as a paid service on request.', 'نعم، تتوفر خدمة الاستلام أو الإرجاع في مطار محمد الخامس مقابل رسوم وعند الطلب.')),
      (_t('Y a-t-il des remises pour les longues locations ?', 'Are there discounts for longer rentals?', 'هل توجد خصومات للإيجار الطويل؟'), _t('Oui, l’agence peut appliquer des remises selon la durée. Elles apparaissent dans le simulateur de prix et sont appliquées automatiquement à votre demande.', 'Yes, the agency can apply discounts depending on the length. They show in the price estimator and are applied automatically to your request.', 'نعم، قد تطبق الوكالة خصومات حسب المدة. تظهر في حاسبة السعر وتُطبق تلقائياً على طلبك.')),
    ];
    return SectionShell(
      color: AppColors.cream,
      maxWidth: 1000,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(eyebrow: 'FAQ', title: _t('Questions fréquentes', 'Frequently asked questions', 'الأسئلة الشائعة')),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFEAE6DF))),
          child: Column(children: [
            for (var i = 0; i < questions.length; i++) ...[
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                  iconColor: AppColors.brass,
                  collapsedIconColor: AppColors.muted,
                  title: Text(questions[i].$1, style: const TextStyle(color: AppColors.ink, fontSize: 14.5, fontWeight: FontWeight.w800)),
                  children: [Align(alignment: AlignmentDirectional.centerStart, child: Text(questions[i].$2, style: const TextStyle(color: AppColors.muted, fontSize: 13.5, height: 1.65)))],
                ),
              ),
              if (i != questions.length - 1) const Divider(height: 1, indent: 20, endIndent: 20, color: Color(0xFFEAE6DF)),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _buildCallToAction(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return SectionShell(
      color: AppColors.forest,
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF245B4B), Color(0xFF0F2B24)]),
      child: Column(children: [
        Text(_t('Prêt à prendre la route ?', 'Ready to hit the road?', 'مستعد لتنطلق؟'), textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: compact ? 28 : 40, fontWeight: FontWeight.w900, letterSpacing: tracking(context, -1))),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(_t('Réservez en ligne en quelques minutes ou contactez directement notre équipe.', 'Book online in a few minutes or contact our team directly.', 'احجز عبر الإنترنت في دقائق أو تواصل مباشرة مع فريقنا.'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 15, height: 1.6)),
        ),
        const SizedBox(height: 26),
        Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
          FilledButton.icon(
            onPressed: _scrollTop,
            icon: const Icon(Icons.search_rounded, size: 19),
            label: Text(_t('Réserver maintenant', 'Book now', 'احجز الآن')),
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18), shape: const StadiumBorder(), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          OutlinedButton.icon(
            onPressed: () => _openUrl('https://wa.me/$agencyWhatsapp'),
            icon: const Icon(Icons.chat_rounded, size: 18),
            label: const Text('WhatsApp'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18), shape: const StadiumBorder(), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          OutlinedButton.icon(
            onPressed: () => _openUrl('tel:$agencyTel1'),
            icon: const Icon(Icons.phone_rounded, size: 18),
            label: Text(_t('Appeler', 'Call', 'اتصل')),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18), shape: const StadiumBorder(), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          ),
        ]),
      ]),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    Widget link(String label, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Text(label, style: const TextStyle(color: Color(0xFFE0C58F), fontSize: 13.5, fontWeight: FontWeight.w600))),
        );
    Widget heading(String text) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(text, style: TextStyle(color: AppColors.gold, fontSize: 11, letterSpacing: tracking(context, 1.5), fontWeight: FontWeight.w800)));

    final brand = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(14)), child: Image.asset('assets/images/logo/logo.png', width: 150, height: 58, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox(width: 150, height: 58))),
      const SizedBox(height: 14),
      Text(_t('Location de voitures simple et confortable au Maroc.', 'Simple and comfortable car rental in Morocco.', 'تأجير سيارات سهل ومريح في المغرب.'), style: const TextStyle(color: Colors.white70, height: 1.6, fontSize: 13.5)),
    ]);
    final links = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      heading(_t('NAVIGATION', 'NAVIGATION', 'التنقل')),
      link(_t('Nos voitures', 'Our cars', 'سياراتنا'), () => _scrollTo(_modelsKey)),
      link(_t('Simulateur de prix', 'Price estimator', 'حاسبة السعر'), () => _scrollTo(_simKey)),
      link(_t('Avis clients', 'Reviews', 'التقييمات'), () => _scrollTo(_reviewsKey)),
      link(_t('Suivre ma demande', 'Track my request', 'تتبع طلبي'), () => context.push('/my-bookings')),
      link(_t('Conditions de location', 'Rental conditions', 'شروط الإيجار'), () => context.push('/conditions?lang=${_language.toLowerCase()}')),
    ]);
    final contact = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      heading(_t('CONTACT & AGENCE', 'CONTACT & AGENCY', 'التواصل والوكالة')),
      FooterLine(icon: Icons.location_on_outlined, text: _siteValue('footerAddress', agencyAddress)),
      FooterLine(icon: Icons.phone_outlined, text: _siteValue('footerPhone', '$agencyPhoneDisplay1 · $agencyPhoneDisplay2'), onTap: () => _openUrl('tel:$agencyTel1')),
      FooterLine(icon: Icons.chat_outlined, text: 'WhatsApp', onTap: () => _openUrl('https://wa.me/$agencyWhatsapp')),
      FooterLine(icon: Icons.access_time, text: _siteValue('footerHours', '${_t('Tous les jours', 'Every day', 'كل يوم')} · $agencyHours')),
    ]);

    return Container(
      key: _footerKey,
      width: double.infinity,
      decoration: const BoxDecoration(color: AppColors.forestDeep, border: Border(top: BorderSide(color: AppColors.brass, width: 3))),
      padding: EdgeInsets.fromLTRB(compact ? 20 : 32, 48, compact ? 20 : 32, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            compact
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [brand, const SizedBox(height: 28), links, const SizedBox(height: 28), contact])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 4, child: brand), const SizedBox(width: 30), Expanded(flex: 3, child: links), const SizedBox(width: 30), Expanded(flex: 4, child: contact)]),
            const SizedBox(height: 34),
            const Divider(color: Color(0x33FFFFFF)),
            const SizedBox(height: 14),
            Text(_t('© AUTO LOCATION ANDALOUSS — Tous droits réservés.', '© AUTO LOCATION ANDALOUSS — All rights reserved.', '© AUTO LOCATION ANDALOUSS — جميع الحقوق محفوظة.'), style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
          ]),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.height});
  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/logo/logo.png',
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(13)),
          child: const Icon(Icons.directions_car_filled_rounded, color: AppColors.gold, size: 23),
        ),
      );
}

class _NavLink extends StatelessWidget {
  const _NavLink({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: AppColors.ink, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      );
}
