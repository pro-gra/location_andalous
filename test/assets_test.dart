import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:location_andalous/features/fleet/data/fleet_images.dart';
import 'package:location_andalous/features/fleet/data/initial_fleet.dart';

void main() {
  test('every fleet model has its own, existing local photos', () {
    final seen = <String>{};
    for (final model in initialCarModels) {
      final variants = FleetImages.variantsFor(model.id);
      expect(variants, isNotEmpty, reason: '${model.id} has no image');
      for (final v in variants) {
        expect(v.asset.startsWith('assets/images/cars/'), isTrue);
        expect(v.asset.startsWith('http'), isFalse);
        expect(File(v.asset).existsSync(), isTrue, reason: 'missing file ${v.asset}');
        expect(seen.add(v.asset), isTrue, reason: '${v.asset} is reused by another model');
      }
    }
  });

  test('two-car models show only black and grey; single MG ZS shows one black car', () {
    for (final id in const ['dacia-logan', 'dacia-sandero', 'peugeot-208', 'renault-clio-5']) {
      expect(FleetImages.variantsFor(id).map((v) => v.label).toList(), ['Noir', 'Gris']);
    }
    expect(FleetImages.variantsFor('mg-zs').map((v) => v.label).toList(), ['Noir']);
  });
}
