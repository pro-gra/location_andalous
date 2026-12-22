#!/usr/bin/env node
"use strict";

/**
 * One-time operational-data reset for AUTO LOCATION ANDALOUSS.
 * Preview is the default. Deletion requires --execute and --confirm=locationandalous.
 * The fleet, models, admins, website content, operational settings and Storage are preserved.
 */

const { applicationDefault, initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT_ID = "locationandalous";
const DATA_COLLECTIONS = [
  "bookings",
  "invoices",
  "payments",
  "reviews",
  "availabilityBlocks",
  "maintenance",
  "expenses",
  "vehicleServiceRecords",
  "customers",
  "chatThreads",
  "_rateLimits",
];

// These collections are intentionally never deleted.
const PRESERVED_COLLECTIONS = new Set([
  "vehicles", "carModels", "admins", "siteContent", "settings",
]);

const args = new Set(process.argv.slice(2));
const has = (value) => args.has(value);
const valueAfter = (prefix) => {
  const found = [...args].find((arg) => arg.startsWith(prefix));
  return found ? found.slice(prefix.length) : null;
};

async function countTree(collectionRef) {
  let total = 0;
  let cursor = null;
  while (true) {
    let query = collectionRef.limit(200);
    if (cursor) query = query.startAfter(cursor);
    const snapshot = await query.get();
    if (snapshot.empty) break;
    for (const doc of snapshot.docs) {
      total += 1;
      const children = await doc.ref.listCollections();
      for (const child of children) total += await countTree(child);
    }
    if (snapshot.size < 200) break;
    cursor = snapshot.docs[snapshot.docs.length - 1];
  }
  return total;
}

async function main() {
  const allowedFlags = new Set([
    "--execute", "--include-financial-records", "--include-customers",
    "--include-maintenance",
  ]);
  const unknownArgs = [...args].filter((arg) =>
    arg.startsWith("--") &&
    !allowedFlags.has(arg) &&
    !arg.startsWith("--project=") &&
    !arg.startsWith("--confirm=")
  );
  if (unknownArgs.length) throw new Error("Unknown argument(s): " + unknownArgs.join(", "));

  const requestedProject = valueAfter("--project=");
  if (requestedProject && requestedProject !== PROJECT_ID) {
    throw new Error("Project mismatch. This script is locked to " + PROJECT_ID + ".");
  }

  const app = initializeApp({
    credential: applicationDefault(),
    projectId: PROJECT_ID,
  }, "locationandalous-operational-reset");
  const db = getFirestore(app);

  console.log("");
  console.log("AUTO LOCATION ANDALOUSS — COMPLETE OPERATIONAL DATA RESET");
  console.log("Target project: " + PROJECT_ID);
  console.log("Mode: " + (has("--execute") ? "DELETE" : "PREVIEW ONLY"));
  console.log("");
  console.log("All known historical/test-data collections are included by default:");

  const counts = [];
  for (const name of DATA_COLLECTIONS) {
    const count = await countTree(db.collection(name));
    counts.push({ name, count });
    console.log("  - " + name + ": " + count + " document(s), including nested subcollections");
  }

  const settings = await db.collection("settings").get();
  const invoiceCounters = settings.docs.filter((doc) => /^invoiceCounter-\d{4}$/.test(doc.id));
  console.log("  - settings invoice counters to reset: " + invoiceCounters.length);

  const topLevel = await db.listCollections();
  const discoveredNames = topLevel.map((ref) => ref.id);
  const knownNames = new Set([...DATA_COLLECTIONS, ...PRESERVED_COLLECTIONS]);
  const unclassified = discoveredNames.filter((name) => !knownNames.has(name)).sort();

  console.log("");
  console.log("Preserved fleet/configuration collections: " + [...PRESERVED_COLLECTIONS].join(", "));
  console.log("Preserved Firebase Storage: all vehicle/gallery images and other Storage objects.");
  console.log("Analytics: this codebase calculates dashboard analytics from bookings; clearing bookings resets those figures.");
  console.log("Unknown top-level collections: " + (unclassified.length ? unclassified.join(", ") : "none"));
  console.log("");

  if (!has("--execute")) {
    console.log("PREVIEW COMPLETE — nothing was deleted.");
    if (unclassified.length) {
      console.log("REVIEW REQUIRED — unknown collections were found. Deletion is blocked until they are classified.");
    }
    await app.delete();
    return;
  }

  if (valueAfter("--confirm=") !== PROJECT_ID) {
    throw new Error("Deletion blocked. Add --confirm=" + PROJECT_ID + " to explicitly confirm the target.");
  }
  if (unclassified.length) {
    throw new Error("Deletion blocked: classify these unknown collections before resetting: " + unclassified.join(", "));
  }

  console.log("FINAL DELETION SUMMARY");
  for (const item of counts) console.log("  " + item.name + ": " + item.count);
  console.log("  settings invoice counters: " + invoiceCounters.length);
  console.log("");
  console.log("Deleting allowlisted historical data...");

  for (const item of counts) {
    if (item.count === 0) continue;
    await db.recursiveDelete(db.collection(item.name));
    console.log("  Deleted " + item.name);
  }

  for (const doc of invoiceCounters) {
    await doc.ref.delete();
    console.log("  Reset invoice counter " + doc.id);
  }

  console.log("");
  console.log("Operational data reset completed.");
  console.log("Fleet, models, admins, site content, all other settings, and Storage were not targeted.");
  await app.delete();
}

main().catch((error) => {
  console.error("");
  console.error("RESET STOPPED: " + (error && error.message ? error.message : error));
  process.exitCode = 1;
});
