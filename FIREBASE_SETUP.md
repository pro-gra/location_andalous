# Firebase setup — AUTO LOCATION ANDALOUSS

The repository now contains the trusted Cloud Functions and deny-by-default Firestore/Storage rules. Firebase is not yet connected to a live project: no Firebase app configuration or credentials are stored in this repository.

## 1. Configure the existing project

Use the existing Firebase project ID: `location-andalous`.

From the project root:

```powershell
npm install -g firebase-tools
firebase login
firebase use location-andalous
dart pub global activate flutterfire_cli
flutterfire configure --project=location-andalous
```

Keep the generated `lib/firebase_options.dart` in your local project. Do not commit service-account keys or private credentials.

## 2. Deploy the trusted backend

```powershell
cd functions
npm install
cd ..
firebase deploy --only functions,firestore:rules,firestore:indexes,storage
```

The Cloud Functions are deployed to `europe-west1`.

## 3. Create the first administrator

1. In Firebase Console, open Authentication and enable Email/Password.
2. Create the agency administrator user in Authentication.
3. Copy that user's UID.
4. In Firestore, create a document in the `admins` collection whose document ID is exactly that UID.
5. Add fields: `enabled` = boolean `true`, `name` = the administrator's display name, and `role` = `owner`.
6. Sign in with that account and call `initializeAgencyData` once from the admin setup workflow (or the Firebase callable emulator).

Never make an admin by trusting a client-side flag. Firestore rules and every admin callable check the matching `admins/{uid}` document.

## 4. Initial fleet and pricing

The initializer creates the five public models and nine known registration records. It seeds a **200 MAD/day starting rate** as a setup default. Confirm and edit every model's actual daily price in the admin pricing screen before accepting live bookings. The initial vehicle statuses are set to available only as initial records; once real reservations and maintenance are entered, availability must be calculated from those records.

## 5. Business safety

- Customer booking requests are pending and do not block a vehicle until an administrator confirms and assigns a physical vehicle.
- Confirmation checks for overlapping confirmed/active bookings in a Firestore transaction.
- Customer booking lookup requires both the generated tracking code and the original phone number.
- Customer documents and physical vehicle registrations are not publicly readable.
- Airport and out-of-zone delivery are tagged separately from free local delivery.
- Payment is not automatically collected by this backend. Record only payments actually received; connect a payment provider before advertising online card payment.

## 6. Before launch

Configure and verify real model prices, terms and conditions, agency contact details, domain, Firebase billing/region, backups, monitoring, privacy notice, and production test accounts. Run Flutter analysis/tests and the Firebase Emulator Suite before publishing.
