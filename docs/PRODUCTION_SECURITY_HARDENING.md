# Production security hardening — final rental application

This branch is based on `feat/whatsapp-discounts-signatures-reviews`, preserving the airport pickup, verified flight lookup, return scheduling, rental pricing, discounts, fleet management, bookings, reviews and existing admin workflows.

No Firebase deployment or live project configuration change is performed by this branch. Security is not certified as complete; review the remaining gates below before production rollout.

## Changes in this branch

- Customer-facing vehicle galleries and the admin fleet gallery use bundled local assets only. Dacia Logan, Dacia Sandero, Peugeot 208 and Renault Clio 5 each show the approved black and grey variants; MG ZS shows its single black variant. Firestore image URLs and external gallery photos are ignored.
- Booking identity collection is reduced to city, full name, phone, CIN and address in Morocco. Airport pickup, flight number/verified flight details, pickup date/time, rental return date/time, delivery selection and pricing remain intact.
- New booking records no longer collect licence number, licence issue date/place, date of birth, passport or free-text customer notes. Existing historical records are not automatically rewritten or deleted.
- Generated contracts and the admin booking overview display city and the requested identity fields.
- Public booking, availability, flight lookup, booking lookup and review callables are rate-limited. Rate-limit keys store a SHA-256 digest of the request IP rather than the raw IP.
- Firebase Storage rules restrict uploads to enabled admins, allowed image/PDF MIME types and file sizes. Contracts remain private.
- Firebase Hosting uses SPA rewrites and security response headers.
- GitHub Actions run Flutter analysis/tests/build, backend syntax/dependency checks, and Firebase rules emulator tests. CodeQL and Dependabot are enabled.

## Required production follow-up

1. **App Check:** register every production app, monitor legitimate traffic, then enable enforcement deliberately for the relevant services. This branch does not force App Check enforcement.
2. **Admin security:** configure MFA and verified-email policy for all administrators; review admin account membership regularly.
3. **Guest chat:** chat currently uses a random thread ID as a bearer capability. Anyone who obtains that ID may be able to access that conversation. Do not expose thread IDs in analytics, URLs or public logs. A future change should move guest chat access behind short-lived signed callable tokens.
4. **Privacy and retention:** define a retention/deletion period, staff access policy and customer privacy notice with the agency's legal adviser. Historical bookings may still contain old licence/passport/date-of-birth fields.
5. **Firebase operations:** configure budget alerts, backups, monitoring and secret rotation in the Firebase/Google Cloud consoles.
6. **Deployment:** review CI results and test airport arrival/return flows, booking creation, contracts, admin review and availability on a staging project before production deployment.

## Verification boundary

This is a code change set, not a live deployment or penetration-test certification. Do not enable App Check enforcement or deploy rules/functions until the relevant staging checks and production console setup are complete.
