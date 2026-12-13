/// A long-rental discount tier set by the owner: from [minDays] days, [percent]% off.
class Discount {
  const Discount({required this.minDays, required this.percent});

  final int minDays;
  final double percent;

  Map<String, dynamic> toMap() => {'minDays': minDays, 'percent': percent == percent.roundToDouble() ? percent.round() : percent};
}

/// Reads the tiers stored on the public site document (`siteContent/home.discounts`).
/// Invalid entries are ignored; the result is sorted by [Discount.minDays].
List<Discount> parseDiscounts(Object? raw) {
  if (raw is! List) return const [];
  final list = <Discount>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final days = item['minDays'];
    final percent = item['percent'];
    if (days is! num || percent is! num) continue;
    final d = days.floor();
    final p = percent.toDouble();
    if (d >= 2 && p > 0 && p <= 90) list.add(Discount(minDays: d, percent: p));
  }
  list.sort((a, b) => a.minDays.compareTo(b.minDays));
  return list;
}

/// Percent off for a rental of [days] days: the tier with the highest minDays
/// that [days] reaches (0 when none).
double discountPercentFor(int days, List<Discount> discounts) {
  var best = 0.0;
  for (final d in discounts) {
    if (days >= d.minDays) best = d.percent;
  }
  return best;
}

/// The next tier above [days], if any (to tell the customer "rent N more days to save X%").
Discount? nextDiscount(int days, List<Discount> discounts) {
  for (final d in discounts) {
    if (d.minDays > days) return d;
  }
  return null;
}

String formatPercent(double percent) =>
    percent == percent.roundToDouble() ? percent.round().toString() : percent.toStringAsFixed(1);

/// Price for [days] days at [dailyRate], after the discount. Rounded to whole MAD,
/// exactly like the server does.
({double subtotal, double percent, double total}) priceFor(double dailyRate, int days, List<Discount> discounts) {
  final subtotal = dailyRate * days;
  final percent = discountPercentFor(days, discounts);
  final total = (subtotal * (1 - percent / 100)).roundToDouble();
  return (subtotal: subtotal, percent: percent, total: total);
}
