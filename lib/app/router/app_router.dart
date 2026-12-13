import 'dart:convert';

import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/pages/admin_access_gate.dart';
import '../../features/booking/presentation/pages/car_booking_page.dart';
import '../../features/bookings/presentation/pages/my_bookings_page.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/legal/presentation/pages/conditions_page.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      name: 'home',
      builder: (context, state) => const HomePage(),
    ),
    GoRoute(
      path: '/car/:modelId',
      name: 'car-booking',
      builder: (context, state) => CarBookingPage(
        modelId: state.pathParameters['modelId']!,
        initialStart: CarBookingPage.parseDate(state.uri.queryParameters['start']),
        initialEnd: CarBookingPage.parseDate(state.uri.queryParameters['end']),
        initialStartTime: state.uri.queryParameters['st'],
        initialEndTime: state.uri.queryParameters['et'],
        initialAirportPickup: state.uri.queryParameters['airport'] == '1',
        initialFlightNumber: state.uri.queryParameters['flight'],
        initialAirportArrivalTime: state.uri.queryParameters['arrival'],
        initialFlightInfo: state.uri.queryParameters['flightInfo'] == null
            ? null
            : Map<String, dynamic>.from(jsonDecode(state.uri.queryParameters['flightInfo']!) as Map),
      ),
    ),
    GoRoute(
      path: '/conditions',
      name: 'conditions',
      builder: (context, state) => ConditionsPage(initialLang: state.uri.queryParameters['lang']),
    ),
    GoRoute(
      path: '/my-bookings',
      name: 'my-bookings',
      builder: (context, state) => const MyBookingsPage(),
    ),
    GoRoute(
      path: '/admin',
      name: 'admin',
      builder: (context, state) => const AdminAccessGate(),
    ),
  ],
);
