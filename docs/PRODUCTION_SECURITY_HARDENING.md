# Production security and release checklist

This branch is based on `feat/fleet-register-invoices-airport-flow`. It deliberately preserves the map-enabled homepage, airport pickup and verified flight lookup, return scheduling, discounts, fleet register, invoices, analytics, maintenance, and the existing admin dashboard.

## Changes in this branch

- Customer fleet cards and booking galleries use the checked-in `FleetImages` assets only. The temporary stock-photo gallery and Firestore-hosted vehicle image URLs are no longer used.
- The admin fleet manager still manages model details, pricing, vehicle records, maintenance and availability, but no longer exposes remote vehicle-photo upload/delete controls.
- New booking requests collect city, full name, phone, CIN and full Morocco address. Driving-licence number/date/place, birth date, passport and free-text notes are no longer requested or written by the new booking flow.
- Admin booking details and generated contracts show city, CIN, address, phone and delivery location.
- Public callable endpoints for availability, flight lookup, booking submission/lookup, review submission and signature submission have transactional per-IP rate limits. Only a SHA-256 hash of the IP/scope key is stored in `_rateLimits`; raw IP addresses are not persisted.
- Customer chat now requires Firebase anonymous authentication. A thread is readable/writable by its owner UID or an enabled admin; possession of the thread ID alone no longer grants access.
- Storage rules restrict public website media uploads to enabled admins and accepted image types/size. Contract objects are admin-only and bounded PDF uploads.
- Admin callable authorization supports optional verified-email and MFA requirements and records a minimal access audit event without customer PII.
- Firebase App Check client activation is wired for mobile providers and for web when a reCAPTCHA v3 site key is supplied. Enforcement remains explicitly disabled until production apps are registered and verified.
- Emulator security tests cover Firestore and Storage rules; CI runs them with Flutter analysis, tests and web build.

## Required Firebase Console / deployment steps

1. **Enable Anonymous Authentication** in Firebase Authentication. The public support chat now signs customers in anonymously so Firestore can bind each thread to one UID.
2. Register the production web app in Firebase App Check, configure reCAPTCHA v3, and build web with:
   `--dart-define=ENABLE_FIREBASE_APP_CHECK=true --dart-define=FIREBASE_APPCHECK_RECAPTCHA_SITE_KEY=<your-recaptcha-v3-site-key>`.
3. Register the production Android and iOS apps in App Check. Add `--dart-define=ENABLE_FIREBASE_APP_CHECK=true` to mobile release builds after provider setup. Register debug tokens for developer builds where needed; never commit or publish debug tokens.
4. Monitor App Check metrics before changing `enforceAppCheck: false` in `functions/index.js` to `true`. Do not enforce until every production client is registered and healthy.
5. Enable verified email for the admin account, then set `REQUIRE_ADMIN_VERIFIED_EMAIL=true` in the project-specific Functions environment file. The backend also has an optional `REQUIRE_ADMIN_MFA` gate, but do **not** enable it until the admin sign-in UI has an MFA challenge/resolver flow and that flow has been tested end-to-end.
6. Configure Firestore TTL for `_rateLimits.expiresAt` so expired rate-limit documents are automatically cleaned up.
7. Configure budget alerts, billing alerts, scheduled backups, monitoring/alerting, and rotate any API keys or provider secrets that may have been exposed.
8. Publish an accurate privacy notice and define the lawful retention/deletion schedule for booking identity data.

## Historical customer records

This branch changes the fields collected by **new** booking requests. It does not automatically rewrite or delete historical Firestore booking documents that may contain driving-licence, passport, birth-date or notes fields. Review the agency's legal/accounting retention requirements before running any migration or deletion.

## Known release gates

- Chat ownership now depends on anonymous Firebase Auth being enabled in the project.
- App Check is activated only where provider configuration is present, and backend enforcement is intentionally staged.
- Verified-email enforcement is optional until its Functions environment flag is enabled. MFA enforcement is not a production-ready switch until the admin sign-in UI supports and has tested the MFA challenge flow.
- The rate-limit collection needs the Firestore TTL policy described above.
- The agency must approve privacy notice wording and retention periods.
- This branch has not been deployed to Firebase. Passing CI is not a substitute for testing the booking, flight lookup, admin, invoices, contract PDF, chat and map flows against a staging Firebase project.

