import '../domain/entities/car_model.dart';
import '../domain/entities/vehicle.dart';

const initialCarModels = <CarModel>[
  CarModel(id: 'dacia-logan', name: 'Dacia Logan'),
  CarModel(id: 'dacia-sandero', name: 'Dacia Sandero'),
  CarModel(id: 'peugeot-208', name: 'Peugeot 208'),
  CarModel(id: 'renault-clio-5', name: 'Renault Clio 5'),
  CarModel(id: 'mg-zs', name: 'MG ZS'),
];

const initialVehicles = <Vehicle>[
  Vehicle(registrationNumber: '65703-A-14', modelId: 'dacia-logan'),
  Vehicle(registrationNumber: '67205-A-14', modelId: 'dacia-logan'),
  Vehicle(registrationNumber: '65704-A-14', modelId: 'dacia-sandero'),
  Vehicle(registrationNumber: '65705-A-14', modelId: 'dacia-sandero'),
  Vehicle(registrationNumber: '65709-A-14', modelId: 'peugeot-208'),
  Vehicle(registrationNumber: '65710-A-14', modelId: 'peugeot-208'),
  Vehicle(registrationNumber: '72987-A-14', modelId: 'mg-zs'),
  Vehicle(registrationNumber: '78248-A-14', modelId: 'renault-clio-5'),
  Vehicle(registrationNumber: '78448-A-14', modelId: 'renault-clio-5'),
];
