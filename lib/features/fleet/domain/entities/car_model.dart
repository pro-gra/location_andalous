class CarModel {
  const CarModel({
    required this.id,
    required this.name,
    this.dailyRateMad,
    this.transmission,
    this.fuel,
    this.seats,
    this.luggage,
    this.doors,
    this.bootLiters,
    this.bodyType,
    this.description,
    this.imageUrls = const [],
    this.isVisible = true,
  });

  final String id;
  final String name;
  final double? dailyRateMad;
  final String? transmission;
  final String? fuel;
  final int? seats;
  final int? luggage;

  /// Number of doors (model level).
  final int? doors;

  /// Approximate boot capacity in litres (manufacturer figure for the model).
  final int? bootLiters;

  /// Body style shown to customers, e.g. "Berline", "SUV compact".
  final String? bodyType;

  /// Short French presentation of the model.
  final String? description;
  final List<String> imageUrls;
  final bool isVisible;
}
