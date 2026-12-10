/// One picture in the homepage gallery.
class GalleryItem {
  const GalleryItem({
    required this.asset,
    required this.titleFr,
    required this.titleEn,
    required this.titleAr,
    required this.categoryFr,
    required this.categoryEn,
    required this.categoryAr,
    this.isCutout = false,
  });

  /// Bundled asset path.
  final String asset;
  final String titleFr;
  final String titleEn;
  final String titleAr;
  final String categoryFr;
  final String categoryEn;
  final String categoryAr;

  /// True for transparent studio PNGs of a car (shown on a limestone
  /// backdrop). False for full-bleed photographs (Moroccan scenery, travel).
  final bool isCutout;
}

const _fleetFr = 'Notre flotte';
const _fleetEn = 'Our fleet';
const _fleetAr = 'أسطولنا';

/// HOW TO ADD A PICTURE
/// 1. Drop the file in `assets/images/gallery/` (it is already declared in
///    pubspec.yaml).
/// 2. Add one `GalleryItem(...)` below. Use `isCutout: false` for full photos.
/// The grid, lightbox and responsive layout adapt automatically.
const galleryItems = <GalleryItem>[
  GalleryItem(
    asset: 'assets/images/cars/dacia_logan/dacia-logan-black.png',
    titleFr: 'Dacia Logan', titleEn: 'Dacia Logan', titleAr: 'داسيا لوغان',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
  GalleryItem(
    asset: 'assets/images/cars/dacia_sandero/sandero-stepway-black.png',
    titleFr: 'Dacia Sandero Stepway', titleEn: 'Dacia Sandero Stepway', titleAr: 'داسيا ساندييرو ستيبواي',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
  GalleryItem(
    asset: 'assets/images/cars/peugeot_208/peugeot-208-black.png',
    titleFr: 'Peugeot 208', titleEn: 'Peugeot 208', titleAr: 'بيجو 208',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
  GalleryItem(
    asset: 'assets/images/cars/renault_clio_5/clio5-black.png',
    titleFr: 'Renault Clio 5', titleEn: 'Renault Clio 5', titleAr: 'رونو كليو 5',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
  GalleryItem(
    asset: 'assets/images/cars/mg_zs/mg-zs-black.png',
    titleFr: 'MG ZS', titleEn: 'MG ZS', titleAr: 'إم جي ZS',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
  GalleryItem(
    asset: 'assets/images/cars/dacia_logan_grey/dacia-logan-grey.png',
    titleFr: 'Dacia Logan, gris', titleEn: 'Dacia Logan, grey', titleAr: 'داسيا لوغان رمادية',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
  GalleryItem(
    asset: 'assets/images/cars/peugeot_grey/peugeot-208-grey.png',
    titleFr: 'Peugeot 208, gris', titleEn: 'Peugeot 208, grey', titleAr: 'بيجو 208 رمادية',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
  GalleryItem(
    asset: 'assets/images/cars/clio5_grey/clio5-grey.png',
    titleFr: 'Renault Clio 5, gris', titleEn: 'Renault Clio 5, grey', titleAr: 'رونو كليو 5 رمادية',
    categoryFr: _fleetFr, categoryEn: _fleetEn, categoryAr: _fleetAr,
    isCutout: true,
  ),
];
