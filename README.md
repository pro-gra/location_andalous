# AUTO LOCATION ANDALOUSS

Flutter car-rental platform for **STE : AUTO LOCATION ANDALOUSS**, targeting Web, Android and iOS.

## Product structure

- Customer website/app: landing page, five public car models, combined vehicle details and booking, and booking tracking.
- Admin workspace: dashboard, fleet planning, physical vehicle management, reservations, contracts, inspections, maintenance and finance.

## Architecture

The project uses feature-first organization:

- `lib/app`: application composition, routing and theme
- `lib/core`: shared constants and reusable infrastructure
- `lib/features/fleet`: public car models and individual physical vehicles
- `lib/features/booking`: vehicle detail and reservation flow
- `lib/features/bookings`: customer booking lookup
- `lib/features/admin`: internal management workspace

State management: Riverpod. Navigation: GoRouter. Calendar: TableCalendar. PDF generation and printing: pdf and printing.

## Fleet model

Customers browse five models. Admins manage nine physical vehicles by registration number. Initial vehicle records are seeded with unknown operational status; availability must be calculated from confirmed bookings and maintenance blocks, not assumed from this static list.

## Firebase

The intended production architecture uses one Firebase project, `location-andalous`, for Authentication, Cloud Firestore and Storage across the public website, admin and mobile app. Firebase app configuration will be added after running FlutterFire configuration for the actual Firebase project. Never commit service-account keys or private credentials.

## Local setup

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

## Product rules

- No Economy/SUV category filters: the customer landing page lists the five actual models directly.
- Prices, availability, booking confirmation, vehicle assignment and payment state must be validated by trusted backend logic.
- A pending booking request is not a confirmed vehicle reservation.
- Admin routes must be protected by authentication and server-enforced authorization before production.
