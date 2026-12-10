import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:location_andalous/features/fleet/data/fleet_images.dart';
import 'package:location_andalous/features/fleet/data/initial_fleet.dart';

void main() {
  test('every fleet model has its own, existing photos', () {
    final seen = <String>{};
    for (final model in initialCarModels) {
      final variants = FleetImages.variantsFor(model.id);
      expect(variants, isNotEmpty, reason: '${model.id} has no image');
      for (final v in variants) {
        expect(File(v.asset).existsSync(), isTrue, reason: 'missing file ${v.asset}');
        expect(seen.add(v.asset), isTrue, reason: '${v.asset} is reused by another model');
      }
    }
  });
}
