import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/reveal.dart';

/// A short band of real facts about the agency, with animated counters.
class StatsBand extends StatelessWidget {
  const StatsBand({super.key, required this.vehicles, required this.models, required this.fromPrice, required this.labels});

  final int vehicles;
  final int models;
  final int fromPrice;

  /// Four labels, in order: vehicles, models, price, hours.
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final items = [
      (vehicles, '', labels[0]),
      (models, '', labels[1]),
      (fromPrice, ' MAD', labels[2]),
      (22, 'h', labels[3]),
    ];
    return Reveal(
      child: Container(
        width: double.infinity,
        color: AppColors.forestDeep,
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 40,
              runSpacing: 24,
              children: [
                for (final item in items)
                  SizedBox(
                    width: 190,
                    child: Column(children: [
                      CountUp(
                        value: item.$1,
                        suffix: item.$2,
                        style: const TextStyle(color: Color(0xFFE0C58F), fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: -1),
                      ),
                      const SizedBox(height: 6),
                      Text(item.$3, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4)),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
