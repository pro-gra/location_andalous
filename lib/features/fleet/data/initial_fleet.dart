import '../domain/entities/car_model.dart';
import '../domain/entities/vehicle.dart';

const initialCarModels = <CarModel>[
  CarModel(
    id: 'dacia-logan',
    name: 'Dacia Logan',
    bodyType: 'Berline',
    seats: 5,
    doors: 4,
    bootLiters: 528,
    description:
        'Berline spacieuse et confortable, réputée pour son très grand coffre. Idéale pour les familles et les longs trajets.',
  ),
  CarModel(
    id: 'dacia-sandero',
    name: 'Dacia Sandero',
    bodyType: 'Citadine surélevée (Stepway)',
    seats: 5,
    doors: 5,
    bootLiters: 328,
    description:
        'Citadine au look baroudeur et à la garde au sol relevée, polyvalente en ville comme sur la route.',
  ),
  CarModel(
    id: 'peugeot-208',
    name: 'Peugeot 208',
    bodyType: 'Citadine',
    seats: 5,
    doors: 5,
    bootLiters: 311,
    description:
        'Citadine moderne et agile au design affirmé, parfaite pour la ville et les escapades.',
  ),
  CarModel(
    id: 'renault-clio-5',
    name: 'Renault Clio 5',
    bodyType: 'Citadine',
    seats: 5,
    doors: 5,
    bootLiters: 391,
    description:
        'Citadine polyvalente et confortable, facile à vivre au quotidien avec un coffre généreux pour sa catégorie.',
  ),
  CarModel(
    id: 'mg-zs',
    name: 'MG ZS',
    bodyType: 'SUV compact',
    seats: 5,
    doors: 5,
    bootLiters: 448,
    description:
        'SUV compact à la position de conduite haute, avec un grand coffre pour partir en famille.',
  ),
];

const initialVehicles = <Vehicle>[
  Vehicle(registrationNumber: '65703-A-14', modelId: 'dacia-logan', color: 'Black'),
  Vehicle(registrationNumber: '67205-A-14', modelId: 'dacia-logan', color: 'Grey'),
  Vehicle(registrationNumber: '65704-A-14', modelId: 'dacia-sandero', color: 'Black'),
  Vehicle(registrationNumber: '65705-A-14', modelId: 'dacia-sandero', color: 'Grey'),
  Vehicle(registrationNumber: '65709-A-14', modelId: 'peugeot-208', color: 'Black'),
  Vehicle(registrationNumber: '65710-A-14', modelId: 'peugeot-208', color: 'Grey'),
  Vehicle(registrationNumber: '72987-A-14', modelId: 'mg-zs', color: 'Black'),
  Vehicle(registrationNumber: '78248-A-14', modelId: 'renault-clio-5', color: 'Black'),
  Vehicle(registrationNumber: '78448-A-14', modelId: 'renault-clio-5', color: 'Grey'),
];
