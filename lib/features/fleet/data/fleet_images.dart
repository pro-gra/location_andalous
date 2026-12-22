/// Single source of truth for customer-facing fleet photography.
///
/// Each model has one illustrative black-car image. This is a model photo only;
/// it does not represent the colour of the physical vehicle assigned to a booking.
abstract final class FleetImages {
  static const _images = <String, String>{
    'dacia-logan': 'assets/images/cars/dacia_logan/dacia-logan-black.png',
    'dacia-sandero': 'assets/images/cars/dacia_sandero/sandero-stepway-black.png',
    'peugeot-208': 'assets/images/cars/peugeot_208/peugeot-208-black.png',
    'renault-clio-5': 'assets/images/cars/renault_clio_5/clio5-black.png',
    'mg-zs': 'assets/images/cars/mg_zs/mg-zs-black.png',
  };

  /// One illustrative photo for [modelId], or null when the model has no photo.
  static String? forModel(String modelId) => _images[modelId];
}
