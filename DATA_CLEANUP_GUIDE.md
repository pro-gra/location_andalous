# Complete operational-data reset — AUTO LOCATION ANDALOUSS

This one-time utility targets Firebase project **locationandalous**. It clears historical/test operational data while preserving the fleet and the configuration required for the website to keep working.

## What is preserved

- `vehicles` — all vehicles, registration numbers, fleet status and vehicle-register fields.
- `carModels` — model catalogue, pricing and publication settings.
- `admins` — administrator accounts and permissions, so the owner can still log in.
- `siteContent` — homepage and website content.
- `settings` — rental pricing, airport day/night pricing, discounts, fleet seed and other operational settings.
- All Firebase Storage objects, including vehicle/gallery images and contract files.
- All bundled files under `assets/images`.

Only invoice counter documents matching `settings/invoiceCounter-YYYY` are reset so the new operating period can start a fresh invoice sequence. Other settings are preserved.

## What is cleared

The script includes all known historical-data collections by default, including every nested subcollection:

- `bookings` — reservations, rental requests and booking history.
- `invoices` and `payments` — invoice and payment history.
- `reviews`.
- `availabilityBlocks` and `maintenance` — calendar/planning blocks and maintenance records.
- `expenses` and `vehicleServiceRecords` — financial and service history.
- `customers` — customer profiles.
- `chatThreads` — conversations and nested messages.
- `_rateLimits` — temporary anti-abuse counters.

Dashboard analytics in this codebase are calculated from booking records rather than stored in a separate analytics collection. Clearing bookings therefore clears the historical analytics displayed by the dashboard.

## Safety checks

- Running without `--execute` is preview-only.
- The script inventories top-level Firestore collections. If it finds any collection outside the known allowlist and preserved list, execution is blocked until that collection is reviewed and classified.
- Deletion requires both `--execute` and `--confirm=locationandalous`.
- Firestore recursive deletion includes nested messages/subcollections.
- The script never targets the fleet, models, admins, website content, normal settings, or Firebase Storage.
- This does not delete Firebase Authentication user accounts. Admin login accounts are intentionally preserved.

## Windows PowerShell

From the project root:

```powershell
git checkout feat/map-version-gallery-booking-security
git pull origin feat/map-version-gallery-booking-security
cd functions
npm install
gcloud auth application-default login
```

### 1. Preview everything

```powershell
node scripts/cleanup-test-data.js
```

The old optional flags are accepted for compatibility but are no longer needed; all known data collections are included automatically.

### 2. Backup and review

Before deletion, create and verify a current Firestore export/backup. Review the entire preview. If unknown collections are listed, stop and inspect them; the script will block execution until they are classified.

### 3. Execute only after backup and review

```powershell
node scripts/cleanup-test-data.js --execute --project=locationandalous --confirm=locationandalous
```

This is irreversible from the script. Do not execute if any records may be genuine business, accounting, legal-retention, customer-support, active rental, or future maintenance records that the agency needs to keep.

No Firebase deployment is required for this data cleanup.
