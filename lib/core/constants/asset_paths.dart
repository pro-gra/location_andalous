/// Centralized paths for the five public vehicle-model galleries.
///
/// Place the matching image files in the folders listed here. Promotional
/// model images belong in Flutter assets; customer/vehicle inspection photos
/// should be uploaded to Firebase Storage instead of bundled with the app.
class AssetPaths {
  AssetPaths._();

  static const logo = 'assets/images/logo/';

  static const daciaLogan = CarGalleryPaths(
    front: 'assets/images/cars/dacia_logan/front.png',
    rear: 'assets/images/cars/dacia_logan/rear.png',
    side: 'assets/images/cars/dacia_logan/side.png',
    interior: 'assets/images/cars/dacia_logan/interior.png',
  );

  static const daciaSandero = CarGalleryPaths(
    front: 'assets/images/cars/dacia_sandero/front.png',
    rear: 'assets/images/cars/dacia_sandero/rear.png',
    side: 'assets/images/cars/dacia_sandero/side.png',
    interior: 'assets/images/cars/dacia_sandero/interior.png',
  );

  static const peugeot208 = CarGalleryPaths(
    front: 'assets/images/cars/peugeot_208/front.png',
    rear: 'assets/images/cars/peugeot_208/rear.png',
    side: 'assets/images/cars/peugeot_208/side.png',
    interior: 'assets/images/cars/peugeot_208/interior.png',
  );

  static const renaultClio5 = CarGalleryPaths(
    front: 'assets/images/cars/renault_clio_5/front.png',
    rear: 'assets/images/cars/renault_clio_5/rear.png',
    side: 'assets/images/cars/renault_clio_5/side.png',
    interior: 'assets/images/cars/renault_clio_5/interior.png',
  );

  static const mgZs = CarGalleryPaths(
    front: 'assets/images/cars/mg_zs/front.png',
    rear: 'assets/images/cars/mg_zs/rear.png',
    side: 'assets/images/cars/mg_zs/side.png',
    interior: 'assets/images/cars/mg_zs/interior.png',
  );
}

/// Standard image slots shared by each public model gallery.
class CarGalleryPaths {
  const CarGalleryPaths({
    required this.front,
    required this.rear,
    required this.side,
    required this.interior,
  });

  final String front;
  final String rear;
  final String side;
  final String interior;

  List<String> get all => [front, rear, side, interior];
}
