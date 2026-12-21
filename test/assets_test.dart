import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:location_andalous/features/fleet/data/fleet_images.dart';
import 'package:location_andalous/features/fleet/data/initial_fleet.dart';

void main() {
  test('fleet galleries contain only the approved local colour variants', () {
    final seen = <String>{};
    for (final model in initialCarModels) {
      final variants = FleetImages.variantsFor(model.id);
      expect(variants, isNotEmpty, reason: '${model.id} has no image');
      expect(variants.every((v) => v.asset.startsWith('assets/images/cars/')), isTrue);
      expect(variants.map((v) => v.label).toList(), model.id == 'mg-zs' ? ['Noir'] : ['Noir', 'Gris']);
      for (final v in variants) {
        expect(File(v.asset).existsSync(), isTrue, reason: 'missing file ${v.asset}');
        expect(seen.add(v.asset), isTrue, reason: '${v.asset} is reused by another model');
      }
    }
  });
}
