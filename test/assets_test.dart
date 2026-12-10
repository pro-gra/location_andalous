import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:location_andalous/features/fleet/data/fleet_images.dart';
import 'package:location_andalous/features/fleet/data/initial_fleet.dart';
import 'package:location_andalous/features/home/data/gallery_items.dart';

void main() {
  test('every fleet model has its own, existing photo', () {
    final seen = <String>{};
    for (final model in initialCarModels) {
      final path = FleetImages.forModel(model.id);
      expect(path, isNotNull, reason: '${model.id} has no image');
      expect(File(path!).existsSync(), isTrue, reason: 'missing file $path');
      expect(seen.add(path), isTrue, reason: '$path is reused by another model');
    }
  });

  test('every gallery picture exists and is unique', () {
    final seen = <String>{};
    for (final item in galleryItems) {
      expect(File(item.asset).existsSync(), isTrue, reason: 'missing ${item.asset}');
      expect(seen.add(item.asset), isTrue, reason: 'duplicate ${item.asset}');
    }
  });
}
