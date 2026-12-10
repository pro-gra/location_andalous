/// Single source of truth for fleet photography.
///
/// Every model maps to its own bundled asset, so no vehicle can ever show
/// another model's picture. Add a new model by adding one entry here.
abstract final class FleetImages {
  static const _byModel = <String, String>{
    'dacia-logan': 'assets/images/cars/dacia_logan/dacia-logan-black.png',
    'dacia-sandero': 'assets/images/cars/dacia_sandero/sandero-stepway-black.png',
    'peugeot-208': 'assets/images/cars/peugeot_208/peugeot-208-black.png',
    'renault-clio-5': 'assets/images/cars/renault_clio_5/clio5-black.png',
    'mg-zs': 'assets/images/cars/mg_zs/mg-zs-black.png',
  };

  /// Asset path for [modelId], or null when the model has no photo yet.
  static String? forModel(String modelId) => _byModel[modelId];
}
