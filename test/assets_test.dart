import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:location_andalous/features/fleet/data/fleet_images.dart';
import 'package:location_andalous/features/fleet/data/initial_fleet.dart';

void main() {
  test('every fleet model has exactly one existing black illustrative photo', () {
    final seen = <String>{};
    for (final model in initialCarModels) {
      final image = FleetImages.forModel(model.id);
      expect(image, isNotNull, reason: '${model.id} has no image');
      expect(image!, contains('black'), reason: '${model.id} must use the black illustrative photo');
      expect(File(image).existsSync(), isTrue, reason: 'missing file $image');
      expect(seen.add(image), isTrue, reason: '$image is reused by another model');
    }
    expect(seen.length, initialCarModels.length);
  });
}
