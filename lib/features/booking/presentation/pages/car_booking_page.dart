import 'package:flutter/material.dart';

import '../../../fleet/data/initial_fleet.dart';

class CarBookingPage extends StatelessWidget {
  const CarBookingPage({super.key, required this.modelId});

  final String modelId;

  @override
  Widget build(BuildContext context) {
    final matches = initialCarModels.where((model) => model.id == modelId);
    final model = matches.isEmpty ? null : matches.first;

    return Scaffold(
      appBar: AppBar(title: const Text('Vehicle details')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: model == null
              ? const Text('Vehicle model not found.')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.directions_car, size: 72),
                    const SizedBox(height: 16),
                    Text(
                      model.name,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Vehicle details, live availability calendar and booking form will be added in the booking feature.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
