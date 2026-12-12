# Firebase setup — AUTO LOCATION ANDALOUSS

The app and backend use the Firebase project ID `locationandalous` (without a hyphen). The Web app configuration supplied for this project is already set in `lib/firebase_options.dart`. Never store service-account credentials in the Flutter app or repository.

## 1. Configure the existing project

Use the confirmed Firebase project ID: `locationandalous`.

From the project root:

```powershell
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
flutterfire configure --project=locationandalous --platforms=web
```

The current Web app configuration is already committed. Run FlutterFire again for Android/iOS only when you register those native apps in this same Firebase project. Firebase Web API keys are public app identifiers; never commit service-account keys or private credentials.

Then install the Flutter packages:

```powershell
flutter pub get
```

## 2. Deploy the trusted backend

```powershell
cd functions
npm install
cd ..
firebase deploy --project locationandalous --only functions,firestore:rules,firestore:indexes,storage
```

The Cloud Functions are configured for `europe-west1` in project `locationandalous`.

## 3. Create the first administrator

1. In Firebase Console, open Authentication and enable Email/Password.
2. Create the agency administrator user in Authentication.
3. Copy that user's UID.
4. In Firestore, create a document in the `admins` collection whose document ID is exactly that UID.
5. Add fields: `enabled` = boolean `true`, `name` = the administrator's display name, and `role` = `owner`.
6. Sign in at `/admin` with that account. Open the dashboard and click **Initialiser les modèles et les 9 véhicules** once. This creates the five public models and nine physical vehicle records.

Never make an admin by trusting a client-side flag. Firestore rules and every admin callable check the matching `admins/{uid}` document.

## 4. Initial fleet and pricing

The initializer creates the five public models and nine known registration records. It seeds a **200 MAD/day starting rate** as a setup default. Confirm and edit every model's actual daily price in the admin pricing screen before accepting live bookings. The initial vehicle statuses are set to available only as initial records; once real reservations and maintenance are entered, availability must be calculated from those records.

## 5. Admin modules now connected

The admin workspace includes protected sign-in, reservation review and vehicle assignment, booking lifecycle actions, live fleet status, maintenance blocks, customer list derived from booking history, MAD payment/expense records, and model pricing. These screens require the Cloud Functions to be deployed and the first admin document to exist.

## 6. Business safety

- Customer booking requests are pending and do not block a vehicle until an administrator confirms and assigns a physical vehicle.
- Confirmation checks for overlapping confirmed/active bookings in a Firestore transaction.
- Customer booking lookup requires both the generated tracking code and the original phone number.
- Customer documents and physical vehicle registrations are not publicly readable.
- Airport and out-of-zone delivery are tagged separately from free local delivery.
- Payment is not automatically collected by this backend. Record only payments actually received; connect a payment provider before advertising online card payment.

## 7. Before launch

Configure and verify real model prices, terms and conditions, agency contact details, domain, Firebase billing/region, backups, monitoring, privacy notice, and production test accounts. Run Flutter analysis/tests and the Firebase Emulator Suite before publishing.

## Déploiement après mise à jour du parc automobile

Le panneau « Voitures » utilise de nouvelles fonctions (`deleteVehicle`, `updateModelDetails`) et la lecture publique de `carModels`. Redéployez :

```
firebase deploy --only functions,firestore:rules,storage
```

Votre compte doit avoir un document `admins/<UID>` avec `enabled: true` (Firestore), sinon les photos et les fonctions sont refusées. Si l'envoi de photo échoue, le message affiché dans l'admin indique la cause exacte.

## Chat, analyses et conditions

Le chat du site écrit dans `chatThreads` (règles dans `firestore.rules`). Déployez les règles :

```
firebase deploy --only firestore:rules
```

Recommandé : activer Firebase App Check pour limiter le spam sur le chat public.
