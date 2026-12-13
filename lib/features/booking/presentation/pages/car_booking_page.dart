import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../fleet/data/fleet_images.dart';
import '../widgets/time_slot_field.dart';
import '../../../fleet/presentation/widgets/car_photo.dart';
import '../../../fleet/data/initial_fleet.dart';
import '../../../fleet/domain/entities/car_model.dart';

/// Detail page of one car model: photos, specifications and the rental request
/// form. Reached from the "available cars" list on the homepage; the dates the
/// customer searched with arrive as [initialStart] / [initialEnd].
class CarBookingPage extends StatefulWidget {
  const CarBookingPage({
    super.key,
    required this.modelId,
    this.initialStart,
    this.initialEnd,
    this.initialStartTime,
    this.initialEndTime,
    this.initialAirportPickup = false,
    this.initialFlightNumber,
    this.initialAirportArrivalTime,
    this.initialFlightInfo,
  });

  final String modelId;
  final DateTime? initialStart;
  final DateTime? initialEnd;
  final String? initialStartTime;
  final String? initialEndTime;
  final bool initialAirportPickup;
  final String? initialFlightNumber;
  final String? initialAirportArrivalTime;
  final Map<String, dynamic>? initialFlightInfo;

  /// Parses a `yyyy-MM-dd` query parameter into a UTC date (the same kind of
  /// value TableCalendar produces). Returns null for anything invalid.
  static DateTime? parseDate(String? value) {
    if (value == null) return null;
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime.utc(y, m, d);
  }

  /// Formats a date for the `start` / `end` query parameters.
  static String formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  State<CarBookingPage> createState() => _CarBookingPageState();
}

class _CarBookingPageState extends State<CarBookingPage> {
  late final DateTime _firstDay = _today();
  late DateTime _focused = widget.initialStart ?? _firstDay;
  late DateTime? _start = widget.initialStart;
  late DateTime? _end = widget.initialEnd;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  final _flightNumber = TextEditingController();
  final _airportArrivalTime = TextEditingController();
  Map<String, dynamic>? _flightInfo;
  Map<String, dynamic> _airportPricing = const {};
  bool _flightLookupLoading = false;
  bool _acceptedConditions = false;
  final _cin = TextEditingController();
  final _license = TextEditingController();
  final _licenseOn = TextEditingController();
  final _licenseAt = TextEditingController();
  final _birth = TextEditingController();
  final _address = TextEditingController();
  final _passport = TextEditingController();
  late String _startTime = widget.initialAirportPickup
      ? (widget.initialStartTime ?? '10:00')
      : (kTimeSlots.contains(widget.initialStartTime) ? widget.initialStartTime! : '10:00');
  late String _endTime = kReturnSlots.contains(widget.initialEndTime) ? widget.initialEndTime! : '10:00';
  String _delivery = 'Mohammedia';
  int _variantIndex = 0;
  bool _isSubmitting = false;
  // Free units for the chosen dates: null = not checked / unknown.
  int? _free;
  bool _checking = false;
  List<Map<String, dynamic>> _discountTiers = const [];
  double? _dailyRateOverride;

  bool get _soldOut => _free != null && _free! < 1;

  Future<void> _checkStock() async {
    final s = _start;
    final e = _end;
    if (s == null || e == null || !e.isAfter(s) || Firebase.apps.isEmpty || (_delivery == 'Aéroport Mohammed V' && _flightInfo == null)) {
      setState(() { _free = null; _checking = false; });
      return;
    }
    setState(() { _checking = true; _free = null; });
    try {
      final res = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('getModelAvailability')
          .call({'startDate': CarBookingPage.formatDate(s), 'endDate': CarBookingPage.formatDate(e), 'startTime': _startTime, 'endTime': _endTime, 'airportPickup': _delivery == 'Aéroport Mohammed V'});
      final entry = ((res.data as Map)['availability'] as Map)[widget.modelId];
      int? free;
      if (entry is Map && ((entry['total'] as num?)?.toInt() ?? 0) > 0) {
        free = (entry['free'] as num?)?.toInt();
      }
      if (!mounted || s != _start || e != _end) return;
      setState(() { _free = free; _checking = false; });
    } catch (_) {
      if (mounted) setState(() => _checking = false);
    }
  }

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime.utc(n.year, n.month, n.day);
  }

  /// Photos published from the admin (empty until the agency uploads some).
  List<String> _uploaded = const [];

  Future<void> _loadDiscountTiers() async {
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('getPublicRentalPricing').call();
      final data = Map<String, dynamic>.from(result.data as Map);
      final rows = data['discountTiers'] as List? ?? const [];
      if (mounted) {
        setState(() {
          _discountTiers = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _airportPricing = Map<String, dynamic>.from(data['airportServicePricing'] as Map? ?? const {});
        });
      }
    } catch (_) {
      // The final price is recalculated and validated by the server on submission.
    }
  }

  Widget _priceEstimate(CarModel model) {
    final start = _start;
    final end = _end;
    if (start == null || end == null || !end.isAfter(start)) return const SizedBox.shrink();
    final days = DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    final dailyRate = _dailyRateOverride ?? model.dailyRateMad ?? 200;
    final subtotal = (dailyRate * days).round();
    final tiers = _discountTiers.where((t) => t['enabled'] != false && days >= (t['minDays'] as num? ?? 999).toInt()).toList()
      ..sort((a, b) => (b['minDays'] as num).compareTo(a['minDays'] as num));
    final percent = tiers.isEmpty ? 0.0 : (tiers.first['percent'] as num).toDouble();
    final discount = (subtotal * percent / 100).round();
    var airportFee = 0;
    String? airportPeriod;
    if (_delivery == 'Aéroport Mohammed V' && _airportArrivalTime.text.contains(':')) {
      int minutes(String value) { final parts = value.split(':'); return (int.tryParse(parts[0]) ?? 0) * 60 + (parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0); }
      final arrivalMinutes = minutes(_airportArrivalTime.text);
      final dayStart = minutes((_airportPricing['dayStartsAt'] ?? '08:00').toString());
      final nightStart = minutes((_airportPricing['nightStartsAt'] ?? '22:00').toString());
      final isDay = dayStart < nightStart ? arrivalMinutes >= dayStart && arrivalMinutes < nightStart : arrivalMinutes >= dayStart || arrivalMinutes < nightStart;
      airportPeriod = isDay ? 'jour' : 'nuit';
      airportFee = ((isDay ? _airportPricing['dayPriceMad'] : _airportPricing['nightPriceMad']) as num?)?.round() ?? (isDay ? 250 : 350);
    }
    final total = subtotal - discount + airportFee;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.hairline)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ESTIMATION EN LIGNE', style: TextStyle(color: AppColors.green, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Row(children: [const Expanded(child: Text('Tarif journalier')), Text('${dailyRate.round()} MAD')]),
        Row(children: [const Expanded(child: Text('Durée')), Text('$days jour(s)')]),
        Row(children: [const Expanded(child: Text('Sous-total')), Text('$subtotal MAD')]),
        if (percent > 0) Row(children: [Expanded(child: Text('Remise longue durée ($percent %)')), Text('- $discount MAD', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800))]),
        if (airportFee > 0) Row(children: [Expanded(child: Text('Livraison aéroport · $airportPeriod')), Text('$airportFee MAD')]),
        const Divider(height: 18),
        Row(children: [const Expanded(child: Text('TOTAL ESTIMÉ', style: TextStyle(fontWeight: FontWeight.w900))), Text('$total MAD', style: const TextStyle(fontSize: 20, color: AppColors.forestDeep, fontWeight: FontWeight.w900))]),
        const SizedBox(height: 5),
        const Text('Le montant final est recalculé par le serveur lors de l’envoi de la demande.', style: TextStyle(fontSize: 10, color: AppColors.muted)),
      ]),
    );
  }

  Future<void> _loadUploadedPhotos() async {
    try {
      final doc = await FirebaseFirestore.instance.collection('carModels').doc(widget.modelId).get();
      final data = doc.data() ?? {};
      final urls = data['imageUrls'];
      final rate = data['dailyRateMad'];
      if (mounted) {
        setState(() {
          if (urls is List) _uploaded = urls.whereType<String>().where((u) => u.trim().isNotEmpty).toList();
          if (rate is num && rate >= 200) _dailyRateOverride = rate.toDouble();
        });
      }
    } catch (_) {
      // Not published yet or offline: the bundled photos are used.
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialAirportPickup) {
      _delivery = 'Aéroport Mohammed V';
      _flightNumber.text = widget.initialFlightNumber ?? '';
      _airportArrivalTime.text = widget.initialAirportArrivalTime ?? '';
      _flightInfo = widget.initialFlightInfo;
    }
    _loadUploadedPhotos();
    _loadDiscountTiers();
    if (_start != null && _end != null) _checkStock();
    // Never let a stale link push the calendar before today.
    if (_focused.isBefore(_firstDay)) _focused = _firstDay;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    _flightNumber.dispose();
    _airportArrivalTime.dispose();
    for (final c in [_cin, _license, _licenseOn, _licenseAt, _birth, _address, _passport]) { c.dispose(); }
    super.dispose();
  }

  String _date(DateTime? d) => d == null
      ? 'À sélectionner'
      : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = initialCarModels.where((m) => m.id == widget.modelId);
    final model = matches.isEmpty ? null : matches.first;
    if (model == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('AUTO LOCATION ANDALOUSS')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Modèle introuvable.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _back, child: const Text('Retour')),
            ],
          ),
        ),
      );
    }

    // Photos published by the agency win; otherwise the bundled colour photos.
    final List<_Shot> variants = _uploaded.isNotEmpty
        ? [for (var i = 0; i < _uploaded.length; i++) _Shot('Photo ${i + 1}', url: _uploaded[i])]
        : [for (final v in FleetImages.variantsFor(model.id)) _Shot(v.label, asset: v.asset), ..._temporaryGalleryFor(model.id)];
    final _Shot? variant = variants.isEmpty ? null : variants[_variantIndex.clamp(0, variants.length - 1)];

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        surfaceTintColor: Colors.transparent,
        shape: const Border(bottom: BorderSide(color: AppColors.hairline)),
        leading: IconButton(
          tooltip: 'Retour',
          onPressed: _back,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text(
          'AUTO LOCATION ANDALOUSS',
          style: TextStyle(fontSize: 14, letterSpacing: 1, fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.home_outlined, size: 18),
            label: const Text('Accueil'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 48),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NOTRE FLOTTE  /  ${model.name.toUpperCase()}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                LayoutBuilder(builder: (context, c) {
                  final narrow = c.maxWidth < 860;
                  final media = _media(model, variants, variant);
                  final summary = _summary(model);
                  if (narrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [media, const SizedBox(height: 24), summary],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 11, child: media),
                      const SizedBox(width: 40),
                      Expanded(flex: 9, child: summary),
                    ],
                  );
                }),
                const SizedBox(height: 30),
                LayoutBuilder(builder: (context, c) {
                  final narrow = c.maxWidth < 860;
                  final specs = _specs(model);
                  final form = _request(model);
                  if (narrow) {
                    return Column(children: [specs, const SizedBox(height: 20), form]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: specs),
                      const SizedBox(width: 22),
                      Expanded(child: form),
                    ],
                  );
                }),
                const SizedBox(height: 20),
                _notice(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<_Shot> _temporaryGalleryFor(String modelId) {
    const galleries = <String, List<String>>{
      'dacia-logan': [
        'https://images.unsplash.com/photo-1492144534655-ae79c964c9d7?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1502877338535-766e1452684a?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1549317661-bd32c8ce0db2?auto=format&fit=crop&w=1400&q=85',
      ],
      'dacia-sandero': [
        'https://images.unsplash.com/photo-1503736334956-4f8f5834bb9b?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1503376780353-7e6692767b70?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1552519507-da3b142c6e3d?auto=format&fit=crop&w=1400&q=85',
      ],
      'peugeot-208': [
        'https://images.unsplash.com/photo-1502877338535-766e1452684a?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1492144534655-ae79c964c9d7?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1555215695-3004980ad54e?auto=format&fit=crop&w=1400&q=85',
      ],
      'renault-clio-5': [
        'https://images.unsplash.com/photo-1549317661-bd32c8ce0db2?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1552519507-da3b142c6e3d?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1503736334956-4f8f5834bb9b?auto=format&fit=crop&w=1400&q=85',
      ],
      'mg-zs': [
        'https://images.unsplash.com/photo-1617814076367-b759c7d7e738?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1555215695-3004980ad54e?auto=format&fit=crop&w=1400&q=85',
        'https://images.unsplash.com/photo-1503376780353-7e6692767b70?auto=format&fit=crop&w=1400&q=85',
      ],
    };
    return [for (var i = 0; i < (galleries[modelId] ?? const []).length; i++) _Shot('Galerie ${i + 1}', url: galleries[modelId]![i])];
  }

  // ---------------------------------------------------------------- photos

  Widget _media(CarModel model, List<_Shot> variants, _Shot? variant) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 16 / 10,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.cream, AppColors.stoneDeep],
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (variant != null)
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: SizedBox.expand(
                      key: ValueKey('${variant.url}${variant.asset}'),
                      child: CarPhoto(
                        imageUrl: variant.url,
                        assetPath: variant.asset,
                        padding: const EdgeInsets.fromLTRB(20, 36, 20, 12),
                        iconSize: 120,
                      ),
                    ),
                  )
                else
                  const Center(child: Icon(Icons.directions_car, size: 120, color: AppColors.green)),
                Positioned(left: 18, top: 18, child: _availableBadge()),
              ],
            ),
          ),
        ),
        if (variants.length > 1) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('GALERIE PHOTO', style: TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.w900)),
              for (var i = 0; i < variants.length; i++)
                _VariantChip(
                  label: variants[i].label,
                  asset: variants[i].asset,
                  url: variants[i].url,
                  selected: i == _variantIndex,
                  onTap: () => setState(() => _variantIndex = i),
                ),
            ],
          ),
        ],
        if (_uploaded.isEmpty) ...[
          const SizedBox(height: 8),
          const Text('Photos illustratives temporaires — elles seront remplacées par vos photos officielles.', style: TextStyle(color: AppColors.muted, fontSize: 10)),
        ],
      ],
    );
  }

  Widget _availableBadge() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: _soldOut ? const Color(0xFF9F3028) : AppColors.green, shape: BoxShape.circle)),
            const SizedBox(width: 7),
            Text(_soldOut ? 'INDISPONIBLE' : 'DISPONIBLE', style: TextStyle(color: _soldOut ? const Color(0xFF9F3028) : AppColors.green, fontSize: 9.5, letterSpacing: 1, fontWeight: FontWeight.w900)),
          ],
        ),
      );

  // --------------------------------------------------------------- summary

  Widget _summary(CarModel model) {
    final hasDates = _start != null && _end != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(width: 28, height: 2, color: AppColors.brass),
            const SizedBox(width: 10),
            Text((model.bodyType ?? 'Voiture').toUpperCase(), style: const TextStyle(color: AppColors.brassDeep, fontSize: 10.5, letterSpacing: 1.6, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 14),
          Text(model.name, style: const TextStyle(color: AppColors.forestDeep, fontSize: 42, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -1.2)),
          const SizedBox(height: 14),
          if (model.description != null)
            Text(model.description!, style: const TextStyle(color: AppColors.muted, fontSize: 15, height: 1.75)),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: _soldOut ? const Color(0xFFFFF5F3) : AppColors.paleGreen, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Icon(_soldOut ? Icons.event_busy_outlined : Icons.event_available_outlined, color: _soldOut ? const Color(0xFF9F3028) : AppColors.green),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  !hasDates
                      ? 'Choisissez vos dates plus bas pour vérifier la disponibilité.'
                      : _checking
                          ? 'Vérification de la disponibilité…'
                          : _soldOut
                              ? 'Non disponible du ${_date(_start)} au ${_date(_end)}. Choisissez d’autres dates ou un autre modèle.'
                              : 'Disponible du ${_date(_start)} au ${_date(_end)}',
                  style: const TextStyle(color: AppColors.forestDeep, fontSize: 13, fontWeight: FontWeight.w700, height: 1.5),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          const Wrap(spacing: 8, runSpacing: 8, children: [
            _Pill(Icons.local_shipping_outlined, 'Livraison gratuite à Mohammedia'),
            _Pill(Icons.support_agent_outlined, 'Assistance agence'),
            _Pill(Icons.event_available_outlined, 'Dates flexibles'),
          ]),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _back,
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Voir les autres voitures'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.forest,
                side: const BorderSide(color: AppColors.hairline),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- specs

  Widget _specs(CarModel model) {
    final tiles = <(IconData, String, String)>[
      (Icons.event_seat_outlined, 'Places', '${model.seats ?? 5}'),
      (Icons.sensor_door_outlined, 'Portes', model.doors == null ? 'Selon modèle' : '${model.doors}'),
      (Icons.luggage_outlined, 'Coffre', model.bootLiters == null ? 'Selon modèle' : '≈ ${model.bootLiters} L'),
      (Icons.directions_car_outlined, 'Carrosserie', model.bodyType ?? 'Selon modèle'),
      (Icons.settings_outlined, 'Boîte de vitesses', 'Selon véhicule attribué'),
      (Icons.local_gas_station_outlined, 'Carburant', 'Selon véhicule attribué'),
    ];
    return _panel('CARACTÉRISTIQUES', [
      LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 420 ? 2 : 1;
        final w = (c.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final t in tiles) SizedBox(width: w, child: _specTile(t.$1, t.$2, t.$3))],
        );
      }),
      const SizedBox(height: 18),
      const Divider(height: 1, color: AppColors.hairline),
      const SizedBox(height: 14),
      _line(Icons.payments_outlined, 'Tarif journalier', 'Communiqué par l’agence'),
      _line(Icons.shield_outlined, 'Conditions de location', 'Communiquées avant confirmation'),
      const SizedBox(height: 10),
      const Text(
        'Les capacités indiquées sont celles du modèle (valeurs approximatives du constructeur). Le véhicule exact, sa boîte et son carburant sont confirmés par notre équipe avant validation.',
        style: TextStyle(color: AppColors.muted, fontSize: 11.5, height: 1.6),
      ),
    ]);
  }

  Widget _specTile(IconData icon, String label, String value) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.hairline)),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.brassSoft, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: AppColors.brassDeep, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label.toUpperCase(), style: const TextStyle(color: AppColors.muted, fontSize: 9, letterSpacing: 1, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
      );

  Widget _line(IconData icon, String title, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(icon, color: AppColors.green, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700))),
          Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(color: AppColors.muted, fontSize: 11.5))),
        ]),
      );

  // ----------------------------------------------------------- request form

  Widget _responsivePair(Widget first, Widget second) => LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 520) {
            return Column(
              children: [
                first,
                const SizedBox(height: 10),
                second,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: first),
              const SizedBox(width: 10),
              Expanded(child: second),
            ],
          );
        },
      );

  Widget _request(CarModel model) => _panel('DEMANDE DE LOCATION', [
        const Text('Choisissez vos dates', style: TextStyle(color: AppColors.ink, fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _dateBox(_delivery == 'Aéroport Mohammed V' ? 'ARRIVÉE DU VOL' : 'DÉPART', _date(_start))),
          const SizedBox(width: 10),
          Expanded(child: _dateBox('RETOUR', _date(_end))),
        ]),
        const SizedBox(height: 8),
        TableCalendar(
          firstDay: _delivery == 'Aéroport Mohammed V' && _start != null ? _start!.add(const Duration(days: 1)) : _firstDay,
          lastDay: _firstDay.add(const Duration(days: 730)),
          focusedDay: _focused,
          rangeSelectionMode: _delivery == 'Aéroport Mohammed V' ? RangeSelectionMode.toggledOff : RangeSelectionMode.toggledOn,
          rangeStartDay: _delivery == 'Aéroport Mohammed V' ? null : _start,
          rangeEndDay: _delivery == 'Aéroport Mohammed V' ? null : _end,
          selectedDayPredicate: _delivery == 'Aéroport Mohammed V' ? (day) => isSameDay(_end, day) : null,
          enabledDayPredicate: _delivery == 'Aéroport Mohammed V' ? (day) => _start != null && day.isAfter(_start!) : null,
          startingDayOfWeek: StartingDayOfWeek.monday,
          availableCalendarFormats: const {CalendarFormat.month: 'Mois'},
          headerStyle: const HeaderStyle(
            titleCentered: true,
            formatButtonVisible: false,
            titleTextStyle: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: 13),
          ),
          calendarStyle: const CalendarStyle(
            todayDecoration: BoxDecoration(color: AppColors.paleGreen, shape: BoxShape.circle),
            todayTextStyle: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700),
            selectedDecoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
            rangeStartDecoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
            rangeEndDecoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
            withinRangeDecoration: BoxDecoration(color: AppColors.paleGreen, shape: BoxShape.circle),
            rangeHighlightColor: AppColors.paleGreen,
            rangeStartTextStyle: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            rangeEndTextStyle: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          onDaySelected: _delivery == 'Aéroport Mohammed V' ? (selectedDay, focusedDay) {
            setState(() {
              _end = selectedDay;
              _focused = focusedDay;
              _free = null;
            });
            _checkStock();
          } : null,
          onRangeSelected: _delivery == 'Aéroport Mohammed V' ? null : (a, b, f) {
            setState(() {
              _start = a;
              _end = b;
              _focused = f;
              _free = null;
            });
            if (a != null && b != null) _checkStock();
          },
          onPageChanged: (d) => _focused = d,
        ),
        const SizedBox(height: 12),
        _responsivePair(
          _delivery == 'Aéroport Mohammed V'
              ? InputDecorator(decoration: const InputDecoration(labelText: 'ARRIVÉE DU VOL'), child: Text(_airportArrivalTime.text.isEmpty ? 'À vérifier' : _airportArrivalTime.text, style: const TextStyle(fontWeight: FontWeight.w800)))
              : TimeSlotField(label: 'HEURE DE DÉPART', value: _startTime, onChanged: (v) { setState(() => _startTime = v); _checkStock(); }),
          TimeSlotField(label: 'HEURE DE RETOUR (max 19h)', slots: kReturnSlots, value: _endTime, onChanged: (v) { setState(() => _endTime = v); _checkStock(); }),
        ),
        const SizedBox(height: 6),
        _priceEstimate(model),
        const SizedBox(height: 8),
        const Text('Départ de 8h à 22h, retour au plus tard à 19h. Une voiture est de nouveau disponible 2 heures après le retour de la location précédente.', style: TextStyle(color: AppColors.muted, fontSize: 10.5, height: 1.4)),
        const SizedBox(height: 12),
        const Text('LIEU DE LIVRAISON', style: TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800)),
        const SizedBox(height: 7),
        DropdownButtonFormField<String>(
          initialValue: _delivery,
          items: const [
            DropdownMenuItem(value: 'Mohammedia', child: Text('Mohammedia')),
            DropdownMenuItem(value: 'Aéroport Mohammed V', child: Text('Aéroport Mohammed V — payant')),
            DropdownMenuItem(value: 'Autre', child: Text('Autre lieu — sur demande')),
          ],
          onChanged: (v) {
            setState(() {
              _delivery = v ?? _delivery;
              if (_delivery != 'Aéroport Mohammed V' && !kTimeSlots.contains(_startTime)) _startTime = '10:00';
            });
            _checkStock();
          },
        ),
        if (_delivery == 'Aéroport Mohammed V') ...[
          const SizedBox(height: 14),
          const Text('INFORMATIONS DU VOL', style: TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800)),
          const SizedBox(height: 7),
          TextField(controller: _flightNumber, onChanged: (_) => setState(() { _flightInfo = null; _start = null; _end = null; _free = null; }), textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Numéro de vol (obligatoire)', hintText: 'Ex. AT 205', prefixIcon: Icon(Icons.flight_outlined))),
          const SizedBox(height: 9),
          Row(children: [
            Expanded(child: TextField(controller: _airportArrivalTime, readOnly: true, decoration: const InputDecoration(labelText: 'Heure d’arrivée vérifiée à Casablanca', hintText: 'Vérifiez le numéro de vol', prefixIcon: Icon(Icons.schedule_outlined)))),
            const SizedBox(width: 9),
            OutlinedButton.icon(onPressed: _flightLookupLoading || _flightNumber.text.trim().isEmpty ? null : _lookupFlight, icon: _flightLookupLoading ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search, size: 17), label: const Text('Vérifier le vol')),
          ]),
          if (_flightInfo != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Vol ${_flightInfo!['flightNumber'] ?? _flightNumber.text} · ${_flightInfo!['airline'] ?? ''} · ${_flightInfo!['flightStatus'] ?? ''}', style: const TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w800))),
          const Padding(padding: EdgeInsets.only(top: 6), child: Text('La disponibilité est calculée depuis l’heure d’arrivée vérifiée du vol. Si vous modifiez la date de départ, vérifiez à nouveau le vol.', style: TextStyle(color: AppColors.muted, fontSize: 10, height: 1.4))),
        ],
        const SizedBox(height: 14),
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom complet', prefixIcon: Icon(Icons.person_outline))),
        const SizedBox(height: 10),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Téléphone', prefixIcon: Icon(Icons.phone_outlined)),
        ),
        const SizedBox(height: 10),
        const SizedBox(height: 4),
        const Text('VOS PAPIERS (pour préparer le contrat)', style: TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(controller: _cin, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'N° de CIN (obligatoire)', prefixIcon: Icon(Icons.badge_outlined))),
        const SizedBox(height: 10),
        TextField(controller: _license, decoration: const InputDecoration(labelText: 'N° de permis de conduire (obligatoire)', prefixIcon: Icon(Icons.credit_card_outlined))),
        const SizedBox(height: 10),
        _responsivePair(
          TextField(controller: _licenseOn, decoration: const InputDecoration(labelText: 'Permis délivré le (jj/mm/aaaa)')),
          TextField(controller: _licenseAt, decoration: const InputDecoration(labelText: 'Permis délivré à')),
        ),
        const SizedBox(height: 10),
        _responsivePair(
          TextField(controller: _birth, decoration: const InputDecoration(labelText: 'Date de naissance')),
          TextField(controller: _passport, decoration: const InputDecoration(labelText: 'Passeport (si étranger)')),
        ),
        const SizedBox(height: 10),
        TextField(controller: _address, decoration: const InputDecoration(labelText: 'Adresse au Maroc', prefixIcon: Icon(Icons.home_outlined))),
        const SizedBox(height: 10),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _acceptedConditions,
          onChanged: (v) => setState(() => _acceptedConditions = v ?? false),
          title: Wrap(children: [
            const Text('J’ai lu et j’accepte les ', style: TextStyle(fontSize: 12)),
            InkWell(onTap: () => context.push('/conditions'), child: const Text('conditions de location', style: TextStyle(fontSize: 12, color: AppColors.green, fontWeight: FontWeight.w800, decoration: TextDecoration.underline))),
          ]),
        ),
        TextField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Message (facultatif)', prefixIcon: Icon(Icons.notes))),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: (_isSubmitting || _checking || _soldOut) ? null : () => _submit(model),
            icon: _isSubmitting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send_rounded),
            label: Text(_isSubmitting ? 'Envoi en cours…' : _soldOut ? 'Indisponible sur ces dates' : 'Envoyer ma demande'),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Aucun compte client n’est nécessaire. La demande reste en attente jusqu’à validation par l’agence.',
          style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.5),
        ),
      ]);

  Future<void> _lookupFlight() async {
    if (_flightNumber.text.trim().isEmpty) return;
    setState(() => _flightLookupLoading = true);
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('lookupAirportFlight')
          .call({'flightNumber': _flightNumber.text.trim().toUpperCase()});
      final data = Map<String, dynamic>.from(result.data as Map);
      if (!mounted) return;
      if (data['found'] == true) {
        final arrivalTime = data['arrivalLocalTime']?.toString();
        final arrivalDate = CarBookingPage.parseDate(data['arrivalDate']?.toString());
        if (arrivalDate == null || arrivalTime == null || !RegExp(r'^\d{2}:\d{2}.hasMatch(arrivalTime)) {
          throw StateError('La date ou l’heure d’arrivée du vol est indisponible.');
        }
        setState(() {
          _start = arrivalDate;
          _end = null;
          _focused = arrivalDate;
          _airportArrivalTime.text = arrivalTime;
          _startTime = arrivalTime;
          _flightInfo = data;
          _free = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vol vérifié. Choisissez uniquement la date de retour.')));
      } else {
        setState(() => _flightInfo = null);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['message']?.toString() ?? 'Vol introuvable.')));
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Recherche du vol impossible.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))));
    } finally {
      if (mounted) setState(() => _flightLookupLoading = false);
    }
  }

  Future<void> _submit(CarModel model) async {
    final start = _start;
    final end = _end;
    if (start == null || end == null || !end.isAfter(start)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choisissez des dates de location valides.')));
      return;
    }
    if (_delivery == 'Aéroport Mohammed V' && (_airportArrivalTime.text.trim().isEmpty || _flightNumber.text.trim().isEmpty || _flightInfo == null)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vérifiez votre numéro de vol avant de continuer avec la prise en charge à l’aéroport.')));
      return;
    }
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renseignez votre nom et votre téléphone.')));
      return;
    }
    if (!_acceptedConditions) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Veuillez accepter les conditions de location.')));
      return;
    }
    if (_cin.text.trim().length < 4 || _license.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renseignez votre numéro de CIN et de permis de conduire.')));
      return;
    }
    if (Firebase.apps.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le service de réservation sera disponible après la configuration Firebase de l’agence.')));
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('submitBookingRequest');
      final result = await callable.call({
        'modelId': model.id,
        'customerName': _name.text.trim(),
        'phone': _phone.text.trim(),
        'notes': _notes.text.trim(),
        'deliveryLocation': _delivery,
        'flightNumber': _flightNumber.text.trim(),
        'flightArrivalDateTime': _delivery == 'Aéroport Mohammed V' && _start != null && _airportArrivalTime.text.trim().isNotEmpty ? '${CarBookingPage.formatDate(_start!)}T${_airportArrivalTime.text.trim()}' : null,
        'flightInfo': _flightInfo,
        'startTime': _startTime,
        'endTime': _endTime,
        'cin': _cin.text.trim(),
        'licenseNumber': _license.text.trim(),
        'licenseIssuedOn': _licenseOn.text.trim(),
        'licenseIssuedAt': _licenseAt.text.trim(),
        'birthDate': _birth.text.trim(),
        'address': _address.text.trim(),
        'passport': _passport.text.trim(),
        'startDate': CarBookingPage.formatDate(start),
        'endDate': CarBookingPage.formatDate(end),
      });
      final data = Map<String, dynamic>.from(result.data as Map);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Demande envoyée'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Votre demande pour ${model.name} a bien été transmise à l’agence. Elle reste en attente de validation.'),
              const SizedBox(height: 16),
              const Text('VOTRE CODE DE SUIVI', style: TextStyle(color: AppColors.brassDeep, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1)),
              const SizedBox(height: 6),
              SelectableText('${data['trackingCode'] ?? ''}', style: const TextStyle(color: AppColors.forestDeep, fontSize: 23, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text('Estimation : ${data['estimatedTotalMad'] ?? '—'} MAD pour ${data['rentalDays'] ?? '—'} jour(s). Le montant définitif sera confirmé par l’agence.'),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.go('/my-bookings');
              },
              child: const Text('Suivre ma demande'),
            ),
          ],
        ),
      );
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Impossible d’envoyer la demande. Réessayez.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Une erreur est survenue. Vérifiez votre connexion puis réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // --------------------------------------------------------------- helpers

  Widget _panel(String title, List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: AppColors.brassDeep, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      );

  Widget _dateBox(String label, String value) => Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(11), border: Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 9, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _notice() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(16)),
        child: const Row(children: [
          Icon(Icons.info_outline, color: AppColors.green),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'La disponibilité, le tarif et le véhicule exact sont confirmés par l’agence avant toute réservation ferme.',
              style: TextStyle(color: AppColors.ink, fontSize: 12, height: 1.6),
            ),
          ),
        ]),
      );
}

class _VariantChip extends StatelessWidget {
  const _VariantChip({required this.label, this.asset, this.url, required this.selected, required this.onTap});
  final String label;
  final String? asset;
  final String? url;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.paleGreen : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? AppColors.green : AppColors.hairline, width: selected ? 1.6 : 1),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 54,
                height: 40,
                child: DecoratedBox(
                  decoration: const BoxDecoration(color: AppColors.stone),
                  child: CarPhoto(imageUrl: url, assetPath: asset, padding: const EdgeInsets.all(3), iconSize: 20),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Text(label, style: TextStyle(color: selected ? AppColors.forest : AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: AppColors.green, size: 15),
          const SizedBox(width: 7),
          Text(label, style: const TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      );
}


/// One picture of the car: an uploaded [url] or a bundled [asset].
class _Shot {
  const _Shot(this.label, {this.url, this.asset});
  final String label;
  final String? url;
  final String? asset;
}
).hasMatch(arrivalTime)) {
          throw StateError('La date ou l’heure d’arrivée du vol est indisponible.');
        }
        setState(() {
          _start = arrivalDate;
          _end = null;
          _focused = arrivalDate;
          _airportArrivalTime.text = arrivalTime;
          _startTime = arrivalTime;
          _flightInfo = data;
          _free = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vol vérifié. Choisissez uniquement la date de retour.')));
      } else {
        setState(() => _flightInfo = null);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['message']?.toString() ?? 'Vol introuvable.')));
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Recherche du vol impossible.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))));
    } finally {
      if (mounted) setState(() => _flightLookupLoading = false);
    }
  }

  Future<void> _submit(CarModel model) async {
    final start = _start;
    final end = _end;
    if (start == null || end == null || !end.isAfter(start)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choisissez des dates de location valides.')));
      return;
    }
    if (_delivery == 'Aéroport Mohammed V' && (_airportArrivalTime.text.trim().isEmpty || _flightNumber.text.trim().isEmpty || _flightInfo == null)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vérifiez votre numéro de vol avant de continuer avec la prise en charge à l’aéroport.')));
      return;
    }
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renseignez votre nom et votre téléphone.')));
      return;
    }
    if (!_acceptedConditions) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Veuillez accepter les conditions de location.')));
      return;
    }
    if (_cin.text.trim().length < 4 || _license.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renseignez votre numéro de CIN et de permis de conduire.')));
      return;
    }
    if (Firebase.apps.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le service de réservation sera disponible après la configuration Firebase de l’agence.')));
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('submitBookingRequest');
      final result = await callable.call({
        'modelId': model.id,
        'customerName': _name.text.trim(),
        'phone': _phone.text.trim(),
        'notes': _notes.text.trim(),
        'deliveryLocation': _delivery,
        'flightNumber': _flightNumber.text.trim(),
        'flightArrivalDateTime': _delivery == 'Aéroport Mohammed V' && _start != null && _airportArrivalTime.text.trim().isNotEmpty ? '${CarBookingPage.formatDate(_start!)}T${_airportArrivalTime.text.trim()}' : null,
        'flightInfo': _flightInfo,
        'startTime': _startTime,
        'endTime': _endTime,
        'cin': _cin.text.trim(),
        'licenseNumber': _license.text.trim(),
        'licenseIssuedOn': _licenseOn.text.trim(),
        'licenseIssuedAt': _licenseAt.text.trim(),
        'birthDate': _birth.text.trim(),
        'address': _address.text.trim(),
        'passport': _passport.text.trim(),
        'startDate': CarBookingPage.formatDate(start),
        'endDate': CarBookingPage.formatDate(end),
      });
      final data = Map<String, dynamic>.from(result.data as Map);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Demande envoyée'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Votre demande pour ${model.name} a bien été transmise à l’agence. Elle reste en attente de validation.'),
              const SizedBox(height: 16),
              const Text('VOTRE CODE DE SUIVI', style: TextStyle(color: AppColors.brassDeep, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1)),
              const SizedBox(height: 6),
              SelectableText('${data['trackingCode'] ?? ''}', style: const TextStyle(color: AppColors.forestDeep, fontSize: 23, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text('Estimation : ${data['estimatedTotalMad'] ?? '—'} MAD pour ${data['rentalDays'] ?? '—'} jour(s). Le montant définitif sera confirmé par l’agence.'),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.go('/my-bookings');
              },
              child: const Text('Suivre ma demande'),
            ),
          ],
        ),
      );
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Impossible d’envoyer la demande. Réessayez.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Une erreur est survenue. Vérifiez votre connexion puis réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // --------------------------------------------------------------- helpers

  Widget _panel(String title, List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: AppColors.brassDeep, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      );

  Widget _dateBox(String label, String value) => Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(11), border: Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 9, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _notice() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(16)),
        child: const Row(children: [
          Icon(Icons.info_outline, color: AppColors.green),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'La disponibilité, le tarif et le véhicule exact sont confirmés par l’agence avant toute réservation ferme.',
              style: TextStyle(color: AppColors.ink, fontSize: 12, height: 1.6),
            ),
          ),
        ]),
      );
}

class _VariantChip extends StatelessWidget {
  const _VariantChip({required this.label, this.asset, this.url, required this.selected, required this.onTap});
  final String label;
  final String? asset;
  final String? url;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.paleGreen : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? AppColors.green : AppColors.hairline, width: selected ? 1.6 : 1),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 54,
                height: 40,
                child: DecoratedBox(
                  decoration: const BoxDecoration(color: AppColors.stone),
                  child: CarPhoto(imageUrl: url, assetPath: asset, padding: const EdgeInsets.all(3), iconSize: 20),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Text(label, style: TextStyle(color: selected ? AppColors.forest : AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: AppColors.green, size: 15),
          const SizedBox(width: 7),
          Text(label, style: const TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      );
}


/// One picture of the car: an uploaded [url] or a bundled [asset].
class _Shot {
  const _Shot(this.label, {this.url, this.asset});
  final String label;
  final String? url;
  final String? asset;
}
