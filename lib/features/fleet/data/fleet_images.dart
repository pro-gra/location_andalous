/// A colour version of a model, with its own photo.
class CarVariant {
  const CarVariant(this.label, this.asset);
  final String label;
  final String asset;
}

/// Single source of truth for fleet photography.
///
/// Every model maps to its own bundled assets, so no vehicle can ever show
/// another model's picture. Add a model or a colour by adding one entry here.
abstract final class FleetImages {
  static const _variants = <String, List<CarVariant>>{
    'dacia-logan': [
      CarVariant('Noir', 'assets/images/cars/dacia_logan/dacia-logan-black.png'),
      CarVariant('Gris', 'assets/images/cars/dacia_logan_grey/dacia-logan-grey.png'),
    ],
    'dacia-sandero': [
      CarVariant('Noir', 'assets/images/cars/dacia_sandero/sandero-stepway-black.png'),
      CarVariant('Gris', 'assets/images/cars/dacia_sandero_grey/sandero-stepway-grey.png'),
    ],
    'peugeot-208': [
      CarVariant('Noir', 'assets/images/cars/peugeot_208/peugeot-208-black.png'),
      CarVariant('Gris', 'assets/images/cars/peugeot_grey/peugeot-208-grey.png'),
    ],
    'renault-clio-5': [
      CarVariant('Noir', 'assets/images/cars/renault_clio_5/clio5-black.png'),
      CarVariant('Gris', 'assets/images/cars/clio5_grey/clio5-grey.png'),
    ],
    'mg-zs': [
      CarVariant('Noir', 'assets/images/cars/mg_zs/mg-zs-black.png'),
    ],
  };

  /// All colour versions of [modelId] (empty when the model has no photo).
  static List<CarVariant> variantsFor(String modelId) => _variants[modelId] ?? const [];

  /// Main (first) photo for [modelId], or null when the model has no photo.
  static String? forModel(String modelId) {
    final list = _variants[modelId];
    return (list == null || list.isEmpty) ? null : list.first.asset;
  }
}
