enum VehicleStatus {
  unknown,
  available,
  reserved,
  rented,
  maintenance,
  unavailable,
}

class Vehicle {
  const Vehicle({
    required this.registrationNumber,
    required this.modelId,
    this.status = VehicleStatus.unknown,
    this.currentMileage,
  });

  final String registrationNumber;
  final String modelId;
  final VehicleStatus status;
  final int? currentMileage;
}
