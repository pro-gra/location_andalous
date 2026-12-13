import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../fleet/domain/entities/car_model.dart';
import '../../../pricing/discounts.dart';

typedef Translate = String Function(String fr, String en, String ar);

/// "How much will it cost?" : pick a car and a number of days and see the
/// price, with the owner's long-rental discounts applied live.
class PriceSimulator extends StatefulWidget {
  const PriceSimulator({super.key, required this.models, required this.discounts, required this.t});

  final List<CarModel> models;
  final List<Discount> discounts;
  final Translate t;

  @override
  State<PriceSimulator> createState() => _PriceSimulatorState();
}

class _PriceSimulatorState extends State<PriceSimulator> {
  String? _modelId;
  int _days = 3;

  CarModel? get _model {
    if (widget.models.isEmpty) return null;
    return widget.models.firstWhere((m) => m.id == _modelId, orElse: () => widget.models.first);
  }

  double _rate(CarModel m) {
    final r = m.dailyRateMad;
    return r == null || r < 200 ? 200 : r;
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final model = _model;
    if (model == null) return const SizedBox.shrink();
    final rate = _rate(model);
    final price = priceFor(rate, _days, widget.discounts);
    final next = nextDiscount(_days, widget.discounts);

    final controls = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('VÉHICULE', 'VEHICLE', 'السيارة'), style: _label),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in widget.models)
          ChoiceChip(
            label: Text(m.name),
            selected: m.id == model.id,
            onSelected: (_) => setState(() => _modelId = m.id),
            labelStyle: TextStyle(color: m.id == model.id ? Colors.white : AppColors.ink, fontWeight: FontWeight.w700, fontSize: 13),
            selectedColor: AppColors.forest,
            backgroundColor: const Color(0xFFF6F4EF),
            side: BorderSide.none,
            showCheckmark: false,
          ),
      ]),
      const SizedBox(height: 22),
      Text(t('DURÉE DE LA LOCATION', 'RENTAL LENGTH', 'مدة الإيجار'), style: _label),
      const SizedBox(height: 8),
      Row(children: [
        _roundButton(Icons.remove_rounded, _days > 1 ? () => setState(() => _days--) : null),
        Expanded(
          child: Column(children: [
            Text('$_days', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: AppColors.forestDeep, height: 1.1)),
            Text(_days > 1 ? t('jours', 'days', 'أيام') : t('jour', 'day', 'يوم'), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
        ),
        _roundButton(Icons.add_rounded, _days < 60 ? () => setState(() => _days++) : null),
      ]),
      Slider(
        value: _days.toDouble().clamp(1, 60),
        min: 1,
        max: 60,
        divisions: 59,
        activeColor: AppColors.forest,
        inactiveColor: const Color(0xFFE6E0D2),
        onChanged: (v) => setState(() => _days = v.round()),
      ),
    ]);

    final summary = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF245B4B), Color(0xFF0F2B24)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(model.name, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        _line(t('Tarif par jour', 'Daily rate', 'السعر لكل يوم'), '${rate.round()} MAD'),
        const SizedBox(height: 8),
        _line('$_days × ${rate.round()} MAD', '${price.subtotal.round()} MAD'),
        if (price.percent > 0) ...[
          const SizedBox(height: 8),
          _line(t('Remise longue durée', 'Long-rental discount', 'خصم الإيجار الطويل'), '− ${formatPercent(price.percent)} %', highlight: true),
        ],
        const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(color: Colors.white24, height: 1)),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(t('TOTAL ESTIMÉ', 'ESTIMATED TOTAL', 'الإجمالي التقديري'), style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800))),
          Text('${price.total.round()} MAD', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
        ]),
        if (next != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .09), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.local_offer_outlined, color: AppColors.goldLight, size: 18),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  t('Louez ${next.minDays} jours ou plus et économisez ${formatPercent(next.percent)} %.', 'Rent ${next.minDays} days or more and save ${formatPercent(next.percent)}%.', 'استأجر ${next.minDays} أيام أو أكثر ووفّر ${formatPercent(next.percent)}٪.'),
                  style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.4),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => context.push('/car/${model.id}'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: Text(t('Réserver ce véhicule', 'Reserve this car', 'احجز هذه السيارة'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          t('Estimation indicative. La réservation est confirmée après validation par notre équipe.', 'Indicative estimate. Your booking is confirmed after our team reviews it.', 'تقدير إرشادي. يتم تأكيد الحجز بعد مراجعته من فريقنا.'),
          style: const TextStyle(color: Color(0xFFB7C9C1), fontSize: 11, height: 1.5),
        ),
      ]),
    );

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 820;
      final controlsCard = Container(
        padding: EdgeInsets.all(wide ? 28 : 20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFE8E3DA))),
        child: controls,
      );
      if (!wide) return Column(children: [controlsCard, const SizedBox(height: 16), summary]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 11, child: controlsCard),
        const SizedBox(width: 20),
        Expanded(flex: 10, child: summary),
      ]);
    });
  }

  static const _label = TextStyle(color: AppColors.muted, fontSize: 10.5, letterSpacing: 1.3, fontWeight: FontWeight.w900);

  Widget _roundButton(IconData icon, VoidCallback? onTap) => Material(
        color: onTap == null ? const Color(0xFFEFEBE2) : AppColors.forest,
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: Padding(padding: const EdgeInsets.all(12), child: Icon(icon, color: onTap == null ? AppColors.muted : Colors.white, size: 22))),
      );

  Widget _line(String label, String value, {bool highlight = false}) => Row(children: [
        Expanded(child: Text(label, style: TextStyle(color: highlight ? AppColors.goldLight : const Color(0xFFD1D5DB), fontSize: 13))),
        Text(value, style: TextStyle(color: highlight ? AppColors.goldLight : Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
      ]);
}
