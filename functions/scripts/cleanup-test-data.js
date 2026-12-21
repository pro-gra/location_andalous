#!/usr/bin/env node
"use strict";

/**
 * One-time Firestore test-data cleanup for AUTO LOCATION ANDALOUSS.
 * Safe by default: preview only unless --execute and --confirm are supplied.
 * Locked to locationandalous. Never targets fleet, admins, settings, site content, or Storage.
 */

const { applicationDefault, initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT_ID = "locationandalous";
const DEFAULT_COLLECTIONS = [
  "bookings",
  "reviews",
  "availabilityBlocks",
  "expenses",
  "vehicleServiceRecords",
  "chatThreads",
  "_rateLimits",
];
const FINANCIAL_COLLECTIONS = ["invoices", "payments"];
const CUSTOMER_COLLECTIONS = ["customers"];
const MAINTENANCE_COLLECTIONS = ["maintenance"];

const args = new Set(process.argv.slice(2));
const has = (value) => args.has(value);
const valueAfter = (prefix) => {
  const found = [...args].find((arg) => arg.startsWith(prefix));
  return found ? found.slice(prefix.length) : null;
};

async function countCollectionTree(collectionRef) {
  let total = 0;
  let cursor = null;
  while (true) {
    let query = collectionRef.limit(200);
    if (cursor) query = query.startAfter(cursor);
    const snapshot = await query.get();
    if (snapshot.empty) break;
    for (const document of snapshot.docs) {
      total += 1;
      const subcollections = await document.ref.listCollections();
      for (const subcollection of subcollections) {
        total += await countCollectionTree(subcollection);
      }
    }
    if (snapshot.size < 200) break;
    cursor = snapshot.docs[snapshot.docs.length - 1];
  }
  return total;
}

async function main() {
  const selected = [...DEFAULT_COLLECTIONS];
  if (has("--include-financial-records")) selected.push(...FINANCIAL_COLLECTIONS);
  if (has("--include-customers")) selected.push(...CUSTOMER_COLLECTIONS);
  if (has("--include-maintenance")) selected.push(...MAINTENANCE_COLLECTIONS);

  const allowedFlags = [
    "--execute",
    "--include-financial-records",
    "--include-customers",
    "--include-maintenance",
  ];
  const unknown = [...args].filter((arg) =>
    arg.startsWith("--") &&
    !allowedFlags.includes(arg) &&
    !arg.startsWith("--project=") &&
    !arg.startsWith("--confirm=")
  );
  if (unknown.length) throw new Error("Unknown argument(s): " + unknown.join(", "));

  const requestedProject = valueAfter("--project=");
  if (requestedProject && requestedProject !== PROJECT_ID) {
    throw new Error("Project mismatch. This script is locked to " + PROJECT_ID + ".");
  }

  const app = initializeApp({
    credential: applicationDefault(),
    projectId: PROJECT_ID,
  }, "locationandalous-test-data-cleanup");
  const db = getFirestore(app);

  console.log("");
  console.log("AUTO LOCATION ANDALOUSS — FIRESTORE CLEANUP");
  console.log("Target project: " + PROJECT_ID);
  console.log("Mode: " + (has("--execute") ? "DELETE" : "PREVIEW ONLY"));
  console.log("");
  console.log("Selected collections (nested subcollections are included):");

  const counts = [];
  for (const name of selected) {
    const count = await countCollectionTree(db.collection(name));
    counts.push({ name, count });
    console.log("  - " + name + ": " + count + " document(s)");
  }

  console.log("");
  console.log("Preserved: vehicles, carModels, admins, siteContent, settings (including fleetSeed and pricing).");
  console.log("Storage is untouched: vehicle/gallery images and contract files are not deleted.");
  console.log("");

  if (!has("--execute")) {
    console.log("PREVIEW COMPLETE — nothing was deleted.");
    console.log("Review the counts before using the explicit execute command in DATA_CLEANUP_GUIDE.md.");
    await app.delete();
    return;
  }

  if (valueAfter("--confirm=") !== PROJECT_ID) {
    throw new Error("Deletion blocked. Add --confirm=" + PROJECT_ID + " to explicitly confirm the target.");
  }

  console.log("FINAL DELETION SUMMARY");
  for (const item of counts) console.log("  " + item.name + ": " + item.count);
  console.log("");
  console.log("Deleting only the selected allowlisted collections...");

  for (const item of counts) {
    if (item.count === 0) continue;
    await db.recursiveDelete(db.collection(item.name));
    console.log("  Deleted " + item.name);
  }

  console.log("");
  console.log("Cleanup completed for the selected collections.");
  console.log("No fleet, model, admin, site, settings, or Storage data was targeted.");
  await app.delete();
}

main().catch((error) => {
  console.error("");
  console.error("CLEANUP STOPPED: " + (error && error.message ? error.message : error));
  process.exitCode = 1;
});
