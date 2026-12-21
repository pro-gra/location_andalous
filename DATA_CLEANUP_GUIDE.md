# Firestore test-data cleanup — AUTO LOCATION ANDALOUSS

This utility is scoped to Firebase project **locationandalous**.

## Safety model

- Running with no arguments is preview-only. It counts documents, including nested subcollections, and deletes nothing.
- Deletion requires both --execute and --confirm=locationandalous.
- The script is locked to the locationandalous project.
- It uses an explicit collection allowlist and Firestore recursive deletion.
- It does not touch Firebase Storage.

## Always preserved

- vehicles — registrations, operational status, mileage and vehicle-register fields.
- carModels — model catalogue, pricing and publication settings.
- admins — administrator accounts and access.
- siteContent — homepage and website content.
- settings — rental discounts, airport day/night pricing and fleetSeed.
- All Storage objects, including site-media vehicle/gallery photos and contracts.
- Bundled assets under assets/images.

Keeping settings/fleetSeed is important: the backend uses it to know that fleet initialization has already happened. Removing it could trigger the initial fleet seeding flow again.

## Default cleanup scope

- bookings — booking/request history and customer details embedded in those records.
- reviews — submitted and moderated reviews.
- availabilityBlocks — manual calendar blocks.
- expenses — recorded expense entries.
- vehicleServiceRecords — service-log entries. Vehicle-register fields stored on each vehicles document are preserved.
- chatThreads — chat threads and nested messages subcollections.
- _rateLimits — temporary anti-abuse counters.

## Optional groups

These may contain genuine business records, so they require separate flags:

- invoices and payments: add --include-financial-records. Only do this if these are test records and the agency has retained any invoices/payment records it is legally or operationally required to keep.
- customers: add --include-customers only if every customer profile in this collection is test data.
- maintenance: add --include-maintenance only if every maintenance record is test data. Real future maintenance blocks affect availability and should remain.

## Run on Windows PowerShell

1. Pull the latest branch and install Functions dependencies:

   git checkout feat/map-version-gallery-booking-security

   git pull origin feat/map-version-gallery-booking-security

   cd functions

   npm install

2. Authenticate Application Default Credentials for the Firebase Admin SDK. This is separate from normal Firebase CLI login:

   gcloud auth application-default login

   Use an account with the required Firestore permissions on locationandalous.

3. Preview the default cleanup. This command cannot delete anything:

   node scripts/cleanup-test-data.js

4. Preview all optional groups too, if they are known to contain test-only data:

   node scripts/cleanup-test-data.js --include-financial-records --include-customers --include-maintenance

5. Only after verifying the preview and ensuring a current Firestore backup/export exists, execute the scope you intend to clear. Example including all optional groups:

   node scripts/cleanup-test-data.js --execute --project=locationandalous --confirm=locationandalous --include-financial-records --include-customers --include-maintenance

   To delete only the default scope, omit the three optional flags.

6. Return to the project root with cd ..

## Important

- Do not deploy Firebase as part of this cleanup. It changes database documents only.
- Do not run the execute command until the owner confirms the preview and a backup is available.
- The script never deletes vehicle records, model records, admin accounts, website content, settings, gallery images, or Storage files.
- Deleting bookings and financial records is irreversible from this script. Confirm that the records are test data and preserve any records required for accounting, legal retention, customer support, or active operations.
