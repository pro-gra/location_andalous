# AUTO LOCATION ANDALOUSS

Flutter car-rental platform for **STE : AUTO LOCATION ANDALOUSS**, targeting Web, Android and iOS.

## Customer experience

- Premium responsive Moroccan car-rental website.
- Five public models, with nine individually registered physical vehicles.
- Date-first search and model detail / booking request.
- Delivery choices: free Mohammedia, Aïn Harrouda, Zenata and Mansouria; paid Mohammed V Airport; other locations on request.
- Booking tracking by unique code plus the original phone number.
- French, English and Arabic homepage with RTL support.

## Agency admin

The `/admin` route is protected by Firebase Authentication and an enabled `admins/{uid}` record. The workspace includes:

- Overview and initial fleet setup.
- Booking review, confirmation/rejection, physical vehicle assignment and rental lifecycle.
- Live fleet status and registration list.
- Calendar of confirmed and active rentals.
- Customer list derived from booking history.
- Maintenance blocks that prevent conflicting vehicle assignments.
- MAD payment and expense ledger.
- Per-model daily pricing.

## Architecture

- Flutter, Riverpod, GoRouter and TableCalendar.
- Firebase Authentication, Cloud Firestore, Cloud Storage and callable Cloud Functions.
- Server-side booking validation and overlap checks.
- Firestore and Storage security rules default to private access.
- PDF and printing packages are present for the future contract workflow.

## Setup

See [FIREBASE_SETUP.md](FIREBASE_SETUP.md) before running the app. The Firebase project is `locationandalous`. See `FIREBASE_SETUP.md` for configuration and deployment.

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

## Fleet and pricing rules

- No Economy/SUV filters: customers see the five actual models directly.
- Nine physical registration records are separate from the five public models.
- The initial 200 MAD/day value is a starting default only. Confirm every model's real rate in the admin pricing section before accepting production bookings.
- Pending requests do not block vehicles. A confirmation must assign a physical vehicle and pass a server-side overlap check.
- Maintenance periods also block overlapping assignments.
- Payment records represent money manually received; no online card processor is connected yet.

## Production checklist

Firebase app configuration and deployment, first admin bootstrap, verified model prices, real business contact details, rental/legal terms, contract generation, inspection/signature workflow, domain/hosting, privacy notice, backups and production tests are required before launch.
