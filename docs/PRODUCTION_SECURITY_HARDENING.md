# Production security hardening

This branch is a staged hardening change set for Firebase project `locationandalous`.
It does not deploy Firebase resources, change live project settings, or merge into
`main`. Security cannot be certified as "100%"; complete the gates below before
accepting production traffic.

## Baseline findings

- Public callable endpoints previously had no server-side throttling.
- New booking tracking codes previously had only 32 bits of entropy.
- The public availability and booking callables could initialize and write fleet
  inventory. Fleet initialization now belongs to the authenticated admin-only
  `initializeAgencyData` callable.
- Chat threads intentionally use a random thread ID as a bearer capability so
  guest customers can use chat without signing in. Anyone who obtains that ID
  can access that conversation under the current Firestore rules. Do not put
  thread IDs in analytics, URLs, support tickets, or public logs. A future
  migration should move guest chat reads/writes behind short-lived signed
  callable access tokens before treating chat as high-assurance private data.
- New booking records store only the requested customer details: city, full
  name, phone, CIN and address in Morocco. Driving-licence number, issue date/place,
  date of birth, passport and free-text customer notes are no longer collected by
  the website booking flow. Existing historical booking documents are not
  automatically rewritten or deleted. Rules restrict direct booking reads/writes
  to enabled admins; retention, deletion, staff access and privacy notice still
  need agency/legal decisions.
- Firebase Web API keys are public client configuration, not server secrets.
  Restrict enabled APIs and allowed web referrers in Google Cloud; never commit
  service-account keys, private signing keys, or messaging provider credentials.

## Changes in this branch

- Public and admin fleet galleries now use only bundled local vehicle assets:
  black and grey for Dacia Logan, Dacia Sandero, Peugeot 208 and Renault Clio 5;
  one black MG ZS image for the single MG ZS vehicle. Firestore gallery URLs
  and externally linked car photos are ignored by customer-facing pages.
- Booking forms, callable validation and generated contracts now collect/show
  only city, customer name, phone, CIN and Morocco address as customer identity
  fields. Delivery selection and rental dates remain booking details.
- New booking attempts are rate-limited before request validation so malformed
  requests cannot bypass the throttle.

1. **Callable abuse controls**
   - Per-IP rate limits on availability, booking submission, booking lookup,
     chat notifications and review submission.
   - Only a SHA-256 digest of the source IP is persisted in the private
     `_rateLimits` collection; records carry a 24-hour expiry timestamp.
   - New tracking codes use 128 bits of randomness. Existing 8-hex-character
     tracking codes remain accepted so old bookings continue to work.
   - Public callables no longer seed fleet documents or create missing model
     documents. An enabled admin must initialize inventory once.

2. **App Check and administrator gates**
   - Cloud Functions exposes App Check enforcement as an explicit reviewed
     switch in `setGlobalOptions` (currently `enforceAppCheck: false`).
   - Optional verified-email and MFA gates are available through
     `REQUIRE_ADMIN_VERIFIED_EMAIL=true` and `REQUIRE_ADMIN_MFA=true`.
   - These flags default to false so a code deployment cannot unexpectedly lock
     out the current web client. Turn them on only after Firebase Console setup
     and a tested client release.
   - Admin callable access is written to Cloud Logging with UID and endpoint;
     customer PII is deliberately excluded.

3. **Storage rules**
   - Public media uploads require an enabled admin, allowed image MIME type,
     matching image extension and a 12 MiB maximum.
   - Contract uploads require an enabled admin, PDF MIME type/extension and a
     20 MiB maximum. Contract reads remain admin-only.
   - MIME/extension checks are not malware scanning and do not prove file
     contents; use a trusted scanning pipeline if uploads become higher risk.

4. **Hosting and delivery**
   - Adds Firebase Hosting configuration for Flutter Web, SPA route fallback,
     no-cache on `index.html`, basic security headers and bounded static-asset
     caching.
   - No Content-Security-Policy is added yet because Firebase Auth, reCAPTCHA,
     Flutter runtime and any analytics integrations must first be inventoried
     and tested against a policy. Add CSP in report-only mode first.

5. **CI**
   - Quality checks now run for all pushed branches and pull requests to the
     main development targets.
   - Backend syntax and high-severity npm dependency audit are checked, along
     with Flutter analyze, tests and web release build.

## Staged rollout (do not skip)

### Stage 0 — verify the baseline

- Confirm Firebase project ID is `locationandalous` and inspect the active
  Firestore/Storage rules in Console before deploying.
- Run `flutter analyze`, `flutter test`, `flutter build web --release`,
  `node --check functions/index.js`, and `npm audit --omit=dev` in
  `functions/`.
- Run Firestore and Storage Rules tests against the Firebase Emulator Suite
  (`security-tests/`); CI now runs these tests automatically.
- Confirm `initializeAgencyData` has already been run and that all five models
  and nine vehicles are present before removing the public seed path.

### Stage 1 — safe code deployment

- Back up Firestore and export current rules.
- Deploy only the reviewed Firestore/Storage rules and Functions from this
  branch, after emulator tests pass.
- Keep both admin environment flags false and App Check enforcement false initially.
- Smoke-test public catalogue, availability, booking, tracking lookup, review,
  chat notifications, admin dashboard, contracts and media uploads.

### Stage 2 — App Check

- Register the actual Web app with reCAPTCHA Enterprise or reCAPTCHA v3 and
  register Android with Play Integrity; register iOS with App Attest/DeviceCheck
  when the iOS app is ready.
- Register and test each platform, then build the Web client with
  `--dart-define=ENABLE_FIREBASE_APP_CHECK=true` and
  `--dart-define=FIREBASE_APPCHECK_RECAPTCHA_SITE_KEY=<registered-site-key>`.
  Android/iOS release builds use the same enable flag with their attestation
  providers. Do not commit a site key in source control; it is public client
  configuration but should still be supplied through the release pipeline.
- Once valid App Check traffic is consistently attested, change
  `enforceAppCheck: false` to `enforceAppCheck: true` in `functions/index.js`
  and deploy Functions in a separately monitored release. Do not rely on a
  runtime `.env` value to change a deployment-time function option.
- Copy `functions/.env.example` to `functions/.env.locationandalous` for the
  optional verified-email and MFA runtime gates.
- Monitor App Check metrics for each product and client platform.
- Enable the explicit `enforceAppCheck: true` switch only after valid traffic
  is consistently attested. Deploy and smoke-test immediately; revert the
  switch if legitimate customers are rejected.

### Stage 3 — administrator account protection

- Verify the owner/admin email addresses and enable MFA in Firebase
  Authentication.
- Confirm recovery methods and test sign-in on a second device.
- Set `REQUIRE_ADMIN_VERIFIED_EMAIL=true` and
  `REQUIRE_ADMIN_MFA=true` only after confirming the ID tokens contain the
  expected verified-email and second-factor claims.
- Keep admin creation restricted to a trusted operator; never expose an admin
  signup flow.

### Stage 4 — data and operations

- Publish a privacy notice describing what identity documents are collected,
  why, who can access them, retention periods and contact/deletion requests.
- Review whether CIN is necessary at initial booking and document its lawful
  purpose. Collect no additional identity fields unless the agency has a clear
  operational and legal need.
- Set a documented retention/deletion schedule for rejected, cancelled and
  completed bookings. Do not delete records required for statutory accounting.
- Enable Firestore TTL on `_rateLimits.expiresAt` so hashed rate-limit records
  are automatically removed after 24 hours.
- Configure scheduled Firestore backups, budget alerts, billing anomaly
  monitoring, Cloud Logging alerts and function max-instance/concurrency limits.
- Review Google Cloud API key restrictions, IAM service accounts, secrets and
  Firebase Authentication providers/domains.

### Stage 5 — GitHub and final release

- Enable branch protection/rulesets for `main`: require pull requests,
  successful CI checks, at least one review where practical, and block force
  pushes/deletion.
- Enable the GitHub dependency graph in repository settings before adding the
  dependency-review workflow (the first attempt was blocked because this repo
  has the graph disabled). Enable secret scanning and push protection where
  available; scan full Git history. Rotate any real credential ever committed.
- Add CSP in report-only mode after listing all legitimate origins; move to
  enforcement only after browser testing.
- Run an independent security review and a production smoke test before merging
  or deploying.

## Deployment commands (operator-run only)

After the branch has passed review and the Firebase project has been backed up:

```powershell
firebase use locationandalous
firebase deploy --only firestore:rules,storage,functions
flutter build web --release
firebase deploy --only hosting
```

Do not run these commands from this automated GitHub change process. Deploy rules,
functions and hosting separately, observe each stage, and keep the previous
release available for rollback.

## Known limitations requiring follow-up

- Guest chat is still a bearer-ID model and should be migrated to signed,
  expiring callable access before the conversation can be considered private
  against ID leakage.
- App Check Flutter client initialization requires Console registration and a
  real reCAPTCHA site key. The client is opt-in and Functions enforcement is
  explicitly false by default in this branch.
- MIME/extension validation is not content inspection or antivirus scanning.
- Firestore rules and Storage rules still require emulator tests and a manual
  compatibility pass against the current app.
- GitHub branch protection, repository secret scanning, Firebase backups,
  billing alerts, IAM and live App Check settings are Console/account controls;
  this repository change cannot enable them.
