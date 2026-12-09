import 'package:flutter/material.dart';

class AdminDashboardPage extends StatelessWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Andalouss · Admin')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Protected admin dashboard foundation. Authentication and role-based access will be connected before production use.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
