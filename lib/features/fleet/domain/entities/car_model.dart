class CarModel {
  const CarModel({
    required this.id,
    required this.name,
    this.dailyRateMad,
    this.transmission,
    this.fuel,
    this.seats,
    this.luggage,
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
  final List<String> imageUrls;
  final bool isVisible;
}
