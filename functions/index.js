const { randomBytes } = require("node:crypto");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { setGlobalOptions } = require("firebase-functions/v2");

initializeApp();
setGlobalOptions({ region: "europe-west1", maxInstances: 10 });

const db = getFirestore();
const ACTIVE_STATUSES = ["confirmed", "active"];
// A pending request keeps a car reserved only this long, so an unanswered
// customer never blocks a car forever. After that the car is bookable again.
const PENDING_HOLD_HOURS = 24;
const PUBLIC_MODELS = [
  { id: "dacia-logan", name: "Dacia Logan", seats: 5, bodyType: "Berline" },
  { id: "dacia-sandero", name: "Dacia Sandero", seats: 5, bodyType: "Citadine surélevée" },
  { id: "peugeot-208", name: "Peugeot 208", seats: 5, bodyType: "Citadine" },
  { id: "renault-clio-5", name: "Renault Clio 5", seats: 5, bodyType: "Citadine" },
  { id: "mg-zs", name: "MG ZS", seats: 5, bodyType: "SUV compact" },
];
const INITIAL_VEHICLES = [
  ["65703-A-14", "dacia-logan"], ["67205-A-14", "dacia-logan"],
  ["65704-A-14", "dacia-sandero"], ["65705-A-14", "dacia-sandero"],
  ["65709-A-14", "peugeot-208"], ["65710-A-14", "peugeot-208"],
  ["72987-A-14", "mg-zs"], ["78248-A-14", "renault-clio-5"],
  ["78448-A-14", "renault-clio-5"],
];

function fail(code, message) {
  throw new HttpsError(code, message);
}

// Callable responses must contain JSON-safe values. Raw Firestore Timestamp
// instances in admin list responses can make every dashboard request fail with
// the opaque Firebase Functions "internal [0]" error.
function serializeCallable(value) {
  if (value == null) return value;
  if (value instanceof Timestamp) return value.toDate().toISOString();
  if (value instanceof Date) return value.toISOString();
  if (Array.isArray(value)) return value.map(serializeCallable);
  if (typeof value === "object") {
    if (typeof value.toDate === "function") return value.toDate().toISOString();
    const result = {};
    for (const [key, nested] of Object.entries(value)) {
      if (nested !== undefined) result[key] = serializeCallable(nested);
    }
    return result;
  }
  if (["string", "number", "boolean"].includes(typeof value)) return value;
  return null;
}

function cleanText(value, max = 180) {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

function normalizePhone(value) {
  return cleanText(value, 32).replace(/[\s().-]/g, "");
}

function parseDate(value, field) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    fail("invalid-argument", `Date invalide: ${field}.`);
  }
  const date = new Date(`${value}T00:00:00.000Z`);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value) {
    fail("invalid-argument", `Date invalide: ${field}.`);
  }
  return date;
}

function dayCount(start, end) {
  return Math.ceil((end.getTime() - start.getTime()) / 86400000);
}

// Opening hours for pick-up and return, and the cleaning/handover gap a car
// needs between one customer's return and the next customer's pick-up.
const OPEN_HOUR = 8;
const CLOSE_HOUR = 22;
// Returns must be done by 19:00 (a late-return penalty applies after that).
const RETURN_CLOSE_HOUR = 19;
const TURNAROUND_HOURS = 2;
const DEFAULT_START_TIME = "08:00";
const DEFAULT_END_TIME = "19:00";

function parseTime(value, field, fallback, closeHour = CLOSE_HOUR) {
  const raw = value === undefined || value === null || value === "" ? fallback : value;
  const m = typeof raw === "string" ? /^(\d{2}):(\d{2})$/.exec(raw) : null;
  if (!m) fail("invalid-argument", `Heure invalide: ${field}.`);
  const minutes = Number(m[1]) * 60 + Number(m[2]);
  if (Number(m[2]) > 59 || minutes < OPEN_HOUR * 60 || minutes > closeHour * 60) {
    fail("invalid-argument", `L'heure de ${field} doit être entre ${OPEN_HOUR}h00 et ${closeHour}h00.`);
  }
  return { text: raw, minutes };
}

// Agency wall-clock time stored as a plain Date (all comparisons use the same
// convention, so no timezone conversion is needed).
function withTime(dateOnly, minutes) {
  return new Date(dateOnly.getTime() + minutes * 60000);
}

// Real start / end of a stored booking, including pick-up and return hours.
function bookingWindow(booking) {
  const sd = storedDateToDate(booking.startDate);
  const ed = storedDateToDate(booking.endDate);
  if (!sd || !ed) return null;
  const toMin = (t, fb) => {
    const m = typeof t === "string" ? /^(\d{2}):(\d{2})$/.exec(t) : null;
    return m ? Number(m[1]) * 60 + Number(m[2]) : fb;
  };
  return {
    start: withTime(sd, toMin(booking.startTime, 8 * 60)),
    end: withTime(ed, toMin(booking.endTime, 19 * 60)),
  };
}

// ---------------------------------------------------------------------------
// Long-rental discounts (set by the owner in the admin, stored on the public
// site document) and owner alerts.
// ---------------------------------------------------------------------------
async function loadDiscounts() {
  const snap = await db.collection("siteContent").doc("home").get();
  const raw = snap.exists ? snap.data().discounts : null;
  if (!Array.isArray(raw)) return [];
  return raw
    .map((d) => ({ minDays: Math.floor(Number(d?.minDays)), percent: Number(d?.percent) }))
    .filter((d) => Number.isFinite(d.minDays) && d.minDays >= 2 && Number.isFinite(d.percent) && d.percent > 0 && d.percent <= 90)
    .sort((a, b) => a.minDays - b.minDays);
}

function discountPercentFor(days, discounts) {
  let best = 0;
  for (const d of discounts) if (days >= d.minDays) best = d.percent;
  return best;
}

// Sends a WhatsApp message to the owner through CallMeBot (free: the owner
// activates it once with their own number and receives an API key). Never
// throws: a failed alert must not break a booking.
async function notifyOwner(text) {
  try {
    const snap = await db.collection("settings").doc("notifications").get();
    const cfg = snap.exists ? snap.data() : null;
    if (!cfg || cfg.enabled !== true || !cfg.whatsappPhone || !cfg.callmebotApiKey) return false;
    const phone = String(cfg.whatsappPhone).replace(/[^0-9]/g, "");
    const url = `https://api.callmebot.com/whatsapp.php?phone=${phone}&text=${encodeURIComponent(text)}&apikey=${encodeURIComponent(cfg.callmebotApiKey)}`;
    const res = await fetch(url, { signal: AbortSignal.timeout(8000) });
    return res.ok;
  } catch (error) {
    console.error("notifyOwner failed", error);
    return false;
  }
}

async function requireAdmin(request) {
  if (!request.auth) fail("unauthenticated", "Connexion administrateur requise.");
  const snap = await db.collection("admins").doc(request.auth.uid).get();
  if (!snap.exists || snap.data().enabled !== true) {
    fail("permission-denied", "Ce compte n'a pas les droits administrateur.");
  }
  return { uid: request.auth.uid, ...snap.data() };
}

function makeTrackingCode() {
  return `AND-${randomBytes(4).toString("hex").toUpperCase()}`;
}

function storedDateToDate(value) {
  if (value instanceof Date) return value;
  if (value && typeof value.toDate === "function") return value.toDate();
  if (typeof value === "string" || typeof value === "number") {
    const parsed = new Date(value);
    return Number.isNaN(parsed.getTime()) ? null : parsed;
  }
  return null;
}

async function findConflicts(transaction, vehicleId, startDate, endDate) {
  // Read by vehicle first, then compare dates in JavaScript. Older records
  // may contain ISO strings while newer records use Firestore Timestamps;
  // filtering by Timestamp in the query silently misses those legacy records.
  const [candidates, maintenance, availabilityBlocks] = await Promise.all([
    transaction.get(db.collection("bookings").where("vehicleId", "==", vehicleId)),
    transaction.get(db.collection("maintenance").where("vehicleId", "==", vehicleId)),
    transaction.get(db.collection("availabilityBlocks").where("vehicleId", "==", vehicleId)),
  ]);

  const gap = TURNAROUND_HOURS * 3600 * 1000;
  const bookingConflict = candidates.docs.some((doc) => {
    const booking = doc.data();
    if (!ACTIVE_STATUSES.includes(booking.status)) return false;
    const win = bookingWindow(booking);
    // An active booking with malformed dates must block assignment rather
    // than risk double-booking the vehicle.
    if (!win) return true;
    // The car is only free again TURNAROUND_HOURS after the previous return,
    // and must be back TURNAROUND_HOURS before the next pick-up.
    return win.start.getTime() < endDate.getTime() + gap && win.end.getTime() + gap > startDate.getTime();
  });

  const maintenanceConflict = maintenance.docs.some((doc) => {
    const block = doc.data();
    if (block.status === "cancelled") return false;
    const blockStart = storedDateToDate(block.startDate);
    const blockEnd = storedDateToDate(block.endDate);
    if (!blockStart || !blockEnd) return true;
    return blockStart < endDate && blockEnd > startDate;
  });

  const availabilityConflict = availabilityBlocks.docs.some((doc) => {
    const block = doc.data();
    if (block.status === "cancelled") return false;
    const blockStart = storedDateToDate(block.startDate);
    const blockEnd = storedDateToDate(block.endDate);
    if (!blockStart || !blockEnd) return true;
    return blockStart < endDate && blockEnd > startDate;
  });

  return bookingConflict || maintenanceConflict || availabilityConflict;
}


// Counts how many units of a model are really free for [start, end).
// A unit is free when the vehicle is "available", has no confirmed/active
// booking, maintenance or manual block on those dates, AND is not already
// claimed by a pending request (pending requests have no vehicle yet, so each
// overlapping one reserves one unit of the model).
async function modelStock(reader, modelId, start, end) {
  const vehicles = await reader.get(db.collection("vehicles").where("modelId", "==", modelId));
  let freeVehicles = 0;
  let total = 0;
  for (const vehicleDoc of vehicles.docs) {
    if (vehicleDoc.data().status === "unavailable") continue;
    total += 1;
    if (vehicleDoc.data().status !== "available") continue;
    const conflict = await findConflicts(reader, vehicleDoc.id, start, end);
    if (!conflict) freeVehicles += 1;
  }
  const pendingSnap = await reader.get(
    db.collection("bookings").where("modelId", "==", modelId).where("status", "==", "pending_review")
  );
  const holdSince = Date.now() - PENDING_HOLD_HOURS * 3600 * 1000;
  const pending = pendingSnap.docs.filter((doc) => {
    const b = doc.data();
    const created = storedDateToDate(b.createdAt);
    if (created && created.getTime() < holdSince) return false;
    const win = bookingWindow(b);
    if (!win) return true;
    const gap = TURNAROUND_HOURS * 3600 * 1000;
    return win.start.getTime() < end.getTime() + gap && win.end.getTime() + gap > start.getTime();
  }).length;
  return { total, free: Math.max(0, freeVehicles - pending) };
}

// Public: which models can be booked for the chosen dates.
exports.getModelAvailability = onCall(async (request) => {
  const startDay = parseDate(request.data?.startDate, "départ");
  const endDay = parseDate(request.data?.endDate, "retour");
  if (dayCount(startDay, endDay) < 1) fail("invalid-argument", "Période invalide.");
  const start = withTime(startDay, parseTime(request.data?.startTime, "départ", DEFAULT_START_TIME).minutes);
  const end = withTime(endDay, parseTime(request.data?.endTime, "retour", DEFAULT_END_TIME, RETURN_CLOSE_HOUR).minutes);
  await ensureFleetSeeded();
  const snap = await db.collection("carModels").get();
  const ids = new Set(PUBLIC_MODELS.map((m) => m.id));
  snap.docs.forEach((d) => ids.add(d.id));
  const reader = { get: (q) => q.get() };
  const availability = {};
  for (const id of ids) {
    availability[id] = await modelStock(reader, id, start, end);
  }
  return { availability };
});

// Creates the five models and the nine vehicles that are missing. Existing
// documents are completed, never overwritten.
async function seedAgencyData() {
  const batch = db.batch();
  const now = Timestamp.now();
  for (const model of PUBLIC_MODELS) {
    const ref = db.collection("carModels").doc(model.id);
    const existing = await ref.get();
    const current = existing.exists ? existing.data() : {};
    const patch = {};
    for (const [key, value] of Object.entries({ ...model, dailyRateMad: 200, isPublished: true })) {
      if (current[key] === undefined) patch[key] = value;
    }
    if (!existing.exists) patch.createdAt = now;
    if (Object.keys(patch).length > 0) {
      patch.updatedAt = now;
      batch.set(ref, patch, { merge: true });
    }
  }
  for (const [registrationNumber, modelId] of INITIAL_VEHICLES) {
    const id = registrationNumber.replace(/[^a-zA-Z0-9]/g, "");
    const ref = db.collection("vehicles").doc(id);
    const existing = await ref.get();
    if (!existing.exists) {
      batch.set(ref, { registrationNumber, modelId, status: "available", currentMileage: null, createdAt: now, updatedAt: now });
    } else if (existing.data().status == null) {
      batch.set(ref, { status: "available", updatedAt: now }, { merge: true });
    }
  }
  await batch.commit();
}

// The agency's nine cars are added automatically the first time the site is
// used, so nobody has to add them by hand. It runs once (a flag document), so
// a car the agency later deletes is never recreated.
let fleetChecked = false;
async function ensureFleetSeeded() {
  if (fleetChecked) return;
  const flag = db.collection("settings").doc("fleetSeed");
  const snap = await flag.get();
  if (!snap.exists) {
    await seedAgencyData();
    await flag.set({ done: true, at: Timestamp.now() });
  }
  fleetChecked = true;
}

// One-time initialization of the five public models and nine physical vehicles.
// An enabled admin must sign in first; create admins/{uid} manually in Firebase
// Console for the first administrator, with { enabled: true, name: "..." }.
exports.initializeAgencyData = onCall(async (request) => {
  await requireAdmin(request);
  await seedAgencyData();
  await db.collection("settings").doc("fleetSeed").set({ done: true, at: Timestamp.now() }, { merge: true });
  return { success: true, modelCount: PUBLIC_MODELS.length, vehicleCount: INITIAL_VEHICLES.length };
});

exports.submitBookingRequest = onCall(async (request) => {
  const data = request.data || {};
  const modelId = cleanText(data.modelId, 60);
  const customerName = cleanText(data.customerName, 100);
  const phone = normalizePhone(data.phone);
  const notes = cleanText(data.notes, 1000);
  const deliveryLocation = cleanText(data.deliveryLocation, 100);

  if (!PUBLIC_MODELS.some((m) => m.id === modelId)) fail("invalid-argument", "Modèle de voiture invalide.");
  if (customerName.length < 2) fail("invalid-argument", "Veuillez renseigner votre nom complet.");
  if (!/^\+?[0-9]{8,15}$/.test(phone)) fail("invalid-argument", "Numéro de téléphone invalide.");
  if (!deliveryLocation) fail("invalid-argument", "Lieu de livraison requis.");

  const startDay = parseDate(data.startDate, "départ");
  const endDay = parseDate(data.endDate, "retour");
  const startT = parseTime(data.startTime, "départ", DEFAULT_START_TIME);
  const endT = parseTime(data.endTime, "retour", DEFAULT_END_TIME, RETURN_CLOSE_HOUR);
  const start = withTime(startDay, startT.minutes);
  const end = withTime(endDay, endT.minutes);
  const cin = cleanText(data.cin, 20).toUpperCase().replace(/\s/g, "");
  const licenseNumber = cleanText(data.licenseNumber, 30);
  if (!/^[A-Z0-9]{4,14}$/.test(cin)) fail("invalid-argument", "Numéro de CIN invalide (lettres et chiffres, sans espaces).");
  if (licenseNumber.length < 4) fail("invalid-argument", "Numéro de permis de conduire requis.");
  const identity = {
    cin,
    licenseNumber,
    licenseIssuedOn: cleanText(data.licenseIssuedOn, 20),
    licenseIssuedAt: cleanText(data.licenseIssuedAt, 60),
    birthDate: cleanText(data.birthDate, 20),
    address: cleanText(data.address, 160),
    passport: cleanText(data.passport, 20),
  };
  await ensureFleetSeeded();
  const today = new Date();
  today.setUTCHours(0, 0, 0, 0);
  const days = dayCount(startDay, endDay);
  if (startDay < today || days < 1 || days > 90) fail("invalid-argument", "Période de location invalide (1 à 90 jours).");

  const modelRef = db.collection("carModels").doc(modelId);
  let modelSnap = await modelRef.get();
  // A public model can be displayed from the bundled catalogue before the
  // agency has run its first setup. Create its safe defaults instead of
  // rejecting a valid customer request with a misleading 404.
  if (!modelSnap.exists) {
    const known = PUBLIC_MODELS.find((item) => item.id === modelId);
    await modelRef.set({
      ...known,
      dailyRateMad: 200,
      isPublished: true,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }, { merge: true });
    modelSnap = await modelRef.get();
  }
  if (modelSnap.data().isPublished === false) {
    fail("failed-precondition", "Ce modèle est temporairement masqué par l'agence. Choisissez un autre modèle ou contactez-nous.");
  }
  const model = modelSnap.data();
  const dailyRateMad = Number(model.dailyRateMad ?? 200);
  const discounts = await loadDiscounts();
  if (!Number.isFinite(dailyRateMad) || dailyRateMad < 200) fail("failed-precondition", "Le tarif de ce modèle n'est pas encore configuré. Contactez l'agence.");

  const trackingCode = makeTrackingCode();
  const bookingRef = db.collection("bookings").doc();
  await db.runTransaction(async (transaction) => {
    // Reserve stock: free vehicles minus pending requests already holding one.
    const stock = await modelStock(transaction, modelId, start, end);
    if (stock.free < 1) {
      fail(
        "failed-precondition",
        "Cette voiture n’est pas disponible sur ces dates. Essayez d’autres dates ou un autre modèle, ou contactez l’agence."
      );
    }
    transaction.create(bookingRef, {
      trackingCode,
      modelId,
      modelName: model.name,
      customerName,
      phone,
      phoneLookup: phone,
      notes,
      deliveryLocation,
      deliveryType: deliveryLocation === "Mohammedia"
        ? "local_free"
        : deliveryLocation === "Aéroport Mohammed V" ? "airport_paid" : "other_on_request",
      ...identity,
      startDate: Timestamp.fromDate(startDay),
      endDate: Timestamp.fromDate(endDay),
      startTime: startT.text,
      endTime: endT.text,
      rentalDays: days,
      dailyRateMad,
      subtotalMad: dailyRateMad * days,
      discountPercent: discountPercentFor(days, discounts),
      estimatedTotalMad: Math.round(dailyRateMad * days * (1 - discountPercentFor(days, discounts) / 100)),
      currency: "MAD",
      status: "pending_review",
      vehicleId: null,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
      source: "website",
    });
  });

  const pct = discountPercentFor(days, discounts);
  const total = Math.round(dailyRateMad * days * (1 - pct / 100));
  await notifyOwner(
    `Nouvelle demande ${trackingCode}\n${model.name}\n${data.startDate} ${startT.text} -> ${data.endDate} ${endT.text}\n${days} jour(s) - ${total} MAD${pct ? ` (remise ${pct}%)` : ""}\n${customerName} - ${phone}`
  );

  return {
    success: true,
    trackingCode,
    status: "pending_review",
    modelName: model.name,
    startDate: data.startDate,
    endDate: data.endDate,
    startTime: startT.text,
    endTime: endT.text,
    rentalDays: days,
    discountPercent: pct,
    estimatedTotalMad: total,
    currency: "MAD",
  };
});

exports.lookupBooking = onCall(async (request) => {
  const code = cleanText(request.data?.trackingCode, 24).toUpperCase();
  const phone = normalizePhone(request.data?.phone);
  if (!/^AND-[A-F0-9]{8}$/.test(code) || !/^\+?[0-9]{8,15}$/.test(phone)) {
    fail("invalid-argument", "Code de suivi ou téléphone invalide.");
  }
  const snap = await db.collection("bookings").where("trackingCode", "==", code).limit(1).get();
  if (snap.empty || snap.docs[0].data().phoneLookup !== phone) {
    fail("not-found", "Aucune réservation trouvée avec ces informations.");
  }
  const b = snap.docs[0].data();
  return {
    trackingCode: b.trackingCode,
    modelName: b.modelName,
    startDate: b.startDate.toDate().toISOString().slice(0, 10),
    endDate: b.endDate.toDate().toISOString().slice(0, 10),
    status: b.status,
    estimatedTotalMad: b.estimatedTotalMad,
    discountPercent: b.discountPercent ?? 0,
    currency: b.currency,
    deliveryLocation: b.deliveryLocation,
  };
});

exports.listAdminBookings = onCall(async (request) => {
  await requireAdmin(request);
  const limit = Math.min(Math.max(Number(request.data?.limit) || 100, 1), 250);
  const snap = await db.collection("bookings").orderBy("createdAt", "desc").limit(limit).get();
  return {
    bookings: snap.docs.map((doc) => {
      const { signaturePng, ...b } = doc.data();
      const signedAt = b.signedAt?.toDate?.();
      return serializeCallable({
        id: doc.id,
        ...b,
        // The picture itself stays on the booking; the list only says it exists.
        signed: Boolean(signaturePng),
        signedAtLabel: signedAt
          ? `${String(signedAt.getUTCDate()).padStart(2, "0")}/${String(signedAt.getUTCMonth() + 1).padStart(2, "0")}/${signedAt.getUTCFullYear()}`
          : "",
        startDate: b.startDate?.toDate?.().toISOString().slice(0, 10) ?? b.startDate ?? null,
        endDate: b.endDate?.toDate?.().toISOString().slice(0, 10) ?? b.endDate ?? null,
      });
    }),
  };
});

exports.listAdminModels = onCall(async (request) => {
  await requireAdmin(request);
  const snap = await db.collection("carModels").get();
  const models = snap.docs.map((doc) => {
    const data = doc.data();
    const known = PUBLIC_MODELS.find((m) => m.id === doc.id);
    return serializeCallable({
      ...data,
      id: doc.id,
      name: data.name || known?.name || doc.id,
    });
  });
  models.sort((a, b) => String(a.name).localeCompare(String(b.name)));
  return { models };
});

exports.listAdminMaintenance = onCall(async (request) => {
  await requireAdmin(request);
  const snap = await db.collection("maintenance").orderBy("startDate", "desc").limit(150).get();
  return {
    records: snap.docs.map((doc) => {
      const item = doc.data();
      return serializeCallable({
        id: doc.id,
        ...item,
        startDate: item.startDate?.toDate?.().toISOString().slice(0, 10) ?? item.startDate ?? null,
        endDate: item.endDate?.toDate?.().toISOString().slice(0, 10) ?? item.endDate ?? null,
      });
    }),
  };
});


// Owner-managed date-based availability blocks. No block means the vehicle is
// available (subject to confirmed bookings and maintenance).
exports.listAdminAvailabilityBlocks = onCall(async (request) => {
  await requireAdmin(request);
  const snap = await db.collection("availabilityBlocks").orderBy("startDate", "desc").limit(150).get();
  return {
    blocks: snap.docs.map((doc) => {
      const item = doc.data();
      return serializeCallable({
        id: doc.id,
        ...item,
        startDate: item.startDate?.toDate?.().toISOString().slice(0, 10) ?? item.startDate ?? null,
        endDate: item.endDate?.toDate?.().toISOString().slice(0, 10) ?? item.endDate ?? null,
      });
    }),
  };
});

exports.createAvailabilityBlock = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const vehicleId = cleanText(request.data?.vehicleId, 128);
  const allVehicles = request.data?.allVehicles === true;
  const reason = cleanText(request.data?.reason, 240) || "Indisponibilité définie par l’agence";
  const start = parseDate(request.data?.startDate, "début de période");
  const end = parseDate(request.data?.endDate, "fin de période");
  if ((!vehicleId && !allVehicles) || end <= start) {
    fail("invalid-argument", "Choisissez un véhicule et une période valide.");
  }

  const created = [];
  await db.runTransaction(async (transaction) => {
    const vehicleDocs = [];
    if (allVehicles) {
      const vehiclesSnap = await transaction.get(db.collection("vehicles").where("status", "==", "available"));
      vehicleDocs.push(...vehiclesSnap.docs);
    } else {
      const vehicleSnap = await transaction.get(db.collection("vehicles").doc(vehicleId));
      if (vehicleSnap.exists) vehicleDocs.push(vehicleSnap);
    }
    if (vehicleDocs.length === 0) fail("not-found", "Aucun véhicule disponible trouvé pour cette action.");

    // Complete all reads before writing anything in the transaction.
    const blockableVehicleIds = new Set();
    for (const vehicleDoc of vehicleDocs) {
      const vehicle = vehicleDoc.data();
      if (vehicle.status !== "available") continue;
      const conflict = await findConflicts(transaction, vehicleDoc.id, start, end);
      if (conflict) {
        if (allVehicles) continue;
        fail("already-exists", `${vehicle.registrationNumber}: la période chevauche une réservation, une maintenance ou une indisponibilité déjà planifiée.`);
      }
      blockableVehicleIds.add(vehicleDoc.id);
    }
    for (const vehicleDoc of vehicleDocs) {
      const vehicle = vehicleDoc.data();
      if (!blockableVehicleIds.has(vehicleDoc.id)) continue;
      const ref = db.collection("availabilityBlocks").doc();
      transaction.create(ref, {
        vehicleId: vehicleDoc.id,
        registrationNumber: vehicle.registrationNumber,
        modelId: vehicle.modelId,
        reason,
        startDate: Timestamp.fromDate(start),
        endDate: Timestamp.fromDate(end),
        status: "blocked",
        createdBy: admin.uid,
        createdAt: Timestamp.now(),
      });
      created.push(ref.id);
    }
    if (created.length === 0) fail("failed-precondition", "Aucun véhicule avec le statut Disponible à bloquer.");
  });
  return { success: true, blockIds: created, count: created.length };
});

exports.cancelAvailabilityBlock = onCall(async (request) => {
  await requireAdmin(request);
  const blockId = cleanText(request.data?.blockId, 128);
  if (!blockId) fail("invalid-argument", "Période invalide.");
  const ref = db.collection("availabilityBlocks").doc(blockId);
  const snap = await ref.get();
  if (!snap.exists) fail("not-found", "Période introuvable.");
  await ref.update({ status: "cancelled", cancelledAt: Timestamp.now() });
  return { success: true, blockId };
});

exports.createMaintenanceBlock = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const vehicleId = cleanText(request.data?.vehicleId, 128);
  const reason = cleanText(request.data?.reason, 240);
  const start = parseDate(request.data?.startDate, "début maintenance");
  const end = parseDate(request.data?.endDate, "fin maintenance");
  if (!vehicleId || !reason || end <= start) fail("invalid-argument", "Informations de maintenance invalides.");
  const vehicleRef = db.collection("vehicles").doc(vehicleId);
  const maintenanceRef = db.collection("maintenance").doc();
  await db.runTransaction(async (transaction) => {
    const vehicle = await transaction.get(vehicleRef);
    if (!vehicle.exists) fail("not-found", "Véhicule introuvable.");
    const conflict = await findConflicts(transaction, vehicleId, start, end);
    if (conflict) fail("already-exists", "Cette période chevauche une réservation ou une autre maintenance.");
    transaction.create(maintenanceRef, {
      vehicleId,
      registrationNumber: vehicle.data().registrationNumber,
      modelId: vehicle.data().modelId,
      reason,
      startDate: Timestamp.fromDate(start),
      endDate: Timestamp.fromDate(end),
      status: "planned",
      createdBy: admin.uid,
      createdAt: Timestamp.now(),
    });
  });
  return { success: true, maintenanceId: maintenanceRef.id };
});

exports.recordPayment = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const amountMad = Number(request.data?.amountMad);
  const bookingId = cleanText(request.data?.bookingId, 128);
  const method = cleanText(request.data?.method, 40);
  const note = cleanText(request.data?.note, 300);
  if (!Number.isFinite(amountMad) || amountMad <= 0 || amountMad > 1000000) fail("invalid-argument", "Montant de paiement invalide.");
  if (!["cash", "bank_transfer", "card", "other"].includes(method)) fail("invalid-argument", "Mode de paiement invalide.");
  if (bookingId) {
    const booking = await db.collection("bookings").doc(bookingId).get();
    if (!booking.exists) fail("not-found", "Réservation associée introuvable.");
  }
  const ref = await db.collection("payments").add({
    bookingId: bookingId || null,
    amountMad,
    method,
    note,
    recordedBy: admin.uid,
    receivedAt: Timestamp.now(),
    createdAt: Timestamp.now(),
  });
  return { success: true, paymentId: ref.id };
});

exports.recordExpense = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const amountMad = Number(request.data?.amountMad);
  const category = cleanText(request.data?.category, 60);
  const note = cleanText(request.data?.note, 300);
  if (!Number.isFinite(amountMad) || amountMad <= 0 || amountMad > 1000000 || !category) {
    fail("invalid-argument", "Dépense invalide.");
  }
  const ref = await db.collection("expenses").add({
    amountMad,
    category,
    note,
    recordedBy: admin.uid,
    spentAt: Timestamp.now(),
    createdAt: Timestamp.now(),
  });
  return { success: true, expenseId: ref.id };
});

exports.listAdminFinance = onCall(async (request) => {
  await requireAdmin(request);
  const [payments, expenses] = await Promise.all([
    db.collection("payments").orderBy("receivedAt", "desc").limit(150).get(),
    db.collection("expenses").orderBy("spentAt", "desc").limit(150).get(),
  ]);
  const serialize = (doc, dateField) => {
    const item = doc.data();
    return serializeCallable({ id: doc.id, ...item });
  };
  return {
    payments: payments.docs.map((doc) => serialize(doc, "receivedAt")),
    expenses: expenses.docs.map((doc) => serialize(doc, "spentAt")),
  };
});

exports.listAdminVehicles = onCall(async (request) => {
  await requireAdmin(request);
  const snap = await db.collection("vehicles").orderBy("registrationNumber").get();
  return {
    vehicles: snap.docs.map((doc) => serializeCallable({ id: doc.id, ...doc.data() })),
  };
});

exports.updateBookingStatus = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const bookingId = cleanText(request.data?.bookingId, 128);
  const nextStatus = cleanText(request.data?.status, 32);
  const vehicleId = cleanText(request.data?.vehicleId, 128);
  if (!bookingId || !["confirmed", "rejected", "cancelled", "active", "completed"].includes(nextStatus)) {
    fail("invalid-argument", "Action de réservation invalide.");
  }

  const bookingRef = db.collection("bookings").doc(bookingId);
  await db.runTransaction(async (transaction) => {
    const bookingSnap = await transaction.get(bookingRef);
    if (!bookingSnap.exists) fail("not-found", "Réservation introuvable.");
    const booking = bookingSnap.data();
    const allowedTransitions = {
      pending_review: ["confirmed", "rejected", "cancelled"],
      confirmed: ["active", "cancelled"],
      active: ["completed", "cancelled"],
    };
    if (!(allowedTransitions[booking.status] || []).includes(nextStatus)) {
      fail("failed-precondition", "Cette transition de réservation n'est pas autorisée.");
    }

    let assignedVehicle = null;
    let chosenVehicleId = vehicleId;
    if (nextStatus === "confirmed") {
      const win = bookingWindow(booking);
      if (!win) fail("failed-precondition", "Dates de la demande invalides.");
      const start = win.start;
      const end = win.end;
      if (!chosenVehicleId) {
        // One-click accept: pick the first free vehicle of the requested model.
        const modelVehicles = await transaction.get(
          db.collection("vehicles").where("modelId", "==", booking.modelId)
        );
        for (const doc of modelVehicles.docs) {
          if (doc.data().status !== "available") continue;
          if (!(await findConflicts(transaction, doc.id, start, end))) {
            chosenVehicleId = doc.id;
            break;
          }
        }
        if (!chosenVehicleId) {
          fail("failed-precondition", "Aucune voiture de ce modèle n’est libre sur ces dates. Refusez la demande ou libérez une voiture.");
        }
      }
      const vehicleRef = db.collection("vehicles").doc(chosenVehicleId);
      const vehicleSnap = await transaction.get(vehicleRef);
      if (!vehicleSnap.exists) fail("not-found", "Véhicule physique introuvable.");
      const vehicle = vehicleSnap.data();
      if (vehicle.modelId !== booking.modelId || vehicle.status === "maintenance" || vehicle.status === "unavailable") {
        fail("failed-precondition", "Ce véhicule ne peut pas être attribué à cette demande.");
      }
      if (await findConflicts(transaction, chosenVehicleId, start, end)) {
        fail("already-exists", "Ce véhicule est déjà réservé sur cette période.");
      }
      assignedVehicle = vehicle.registrationNumber;
      transaction.update(vehicleRef, { updatedAt: Timestamp.now() });
    }

    transaction.update(bookingRef, {
      status: nextStatus,
      // Keep the assigned vehicle when a confirmed rental starts or finishes.
      vehicleId: nextStatus === "confirmed" ? chosenVehicleId : (booking.vehicleId ?? null),
      vehicleRegistration: nextStatus === "confirmed"
        ? assignedVehicle
        : (booking.vehicleRegistration ?? null),
      processedBy: admin.uid,
      processedAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });
  });

  return { success: true, bookingId, status: nextStatus };
});

exports.upsertVehicle = onCall(async (request) => {
  await requireAdmin(request);
  const registrationNumber = cleanText(request.data?.registrationNumber, 32).toUpperCase();
  const modelId = cleanText(request.data?.modelId, 60);
  const status = cleanText(request.data?.status, 24);
  const mileage = request.data?.currentMileage;
  if (!registrationNumber) fail("invalid-argument", "Indiquez l'immatriculation du véhicule.");
  if (!PUBLIC_MODELS.some((m) => m.id === modelId) && !(await db.collection("carModels").doc(modelId).get()).exists) {
    fail("invalid-argument", "Modèle inconnu.");
  }
  if (!["available", "maintenance", "unavailable"].includes(status)) fail("invalid-argument", "Statut véhicule invalide.");
  if (mileage != null && (!Number.isInteger(mileage) || mileage < 0)) fail("invalid-argument", "Kilométrage invalide.");
  const id = registrationNumber.replace(/[^a-zA-Z0-9]/g, "");
  await db.collection("vehicles").doc(id).set({
    registrationNumber, modelId, status, currentMileage: mileage ?? null,
    updatedAt: Timestamp.now(),
  }, { merge: true });
  return { success: true, vehicleId: id };
});


// Called by the website right after a customer starts a chat: alerts the owner
// once per conversation.
exports.notifyNewChat = onCall(async (request) => {
  const threadId = cleanText(request.data?.threadId, 40);
  if (!threadId) fail("invalid-argument", "Conversation inconnue.");
  const ref = db.collection("chatThreads").doc(threadId);
  const snap = await ref.get();
  if (!snap.exists || snap.data().ownerNotified) return { sent: false };
  const t = snap.data();
  await ref.set({ ownerNotified: true }, { merge: true });
  const sent = await notifyOwner(`Nouveau message sur le site\n${t.customerName} - ${t.phone}\n${String(t.lastText || "").slice(0, 200)}`);
  return { sent };
});

exports.sendTestNotification = onCall(async (request) => {
  await requireAdmin(request);
  const sent = await notifyOwner("Test : les alertes WhatsApp de AUTO LOCATION ANDALOUSS fonctionnent.");
  if (!sent) fail("failed-precondition", "Message non envoyé. Vérifiez le numéro, la clé CallMeBot et que les alertes sont activées.");
  return { sent };
});

// A customer reviews a COMPLETED rental. Proof = tracking code + phone, so only
// real customers can review, once per booking. The owner approves it before it
// appears on the site.
exports.submitReview = onCall(async (request) => {
  const code = cleanText(request.data?.trackingCode, 24).toUpperCase();
  const phone = normalizePhone(request.data?.phone);
  const rating = Math.round(Number(request.data?.rating));
  const comment = cleanText(request.data?.comment, 400);
  if (!/^AND-[A-F0-9]{8}$/.test(code) || !/^\+?[0-9]{8,15}$/.test(phone)) fail("invalid-argument", "Code de suivi ou téléphone invalide.");
  if (!(rating >= 1 && rating <= 5)) fail("invalid-argument", "Choisissez une note de 1 à 5.");
  const snap = await db.collection("bookings").where("trackingCode", "==", code).limit(1).get();
  if (snap.empty || snap.docs[0].data().phoneLookup !== phone) fail("not-found", "Aucune réservation trouvée avec ces informations.");
  const booking = snap.docs[0].data();
  if (booking.status !== "completed") fail("failed-precondition", "Vous pourrez laisser un avis une fois votre location terminée.");
  const ref = db.collection("reviews").doc(snap.docs[0].id);
  if ((await ref.get()).exists) fail("already-exists", "Vous avez déjà laissé un avis pour cette location. Merci !");
  const parts = String(booking.customerName || "Client").trim().split(/\s+/);
  const displayName = parts.length > 1 ? `${parts[0]} ${parts[parts.length - 1][0]}.` : parts[0];
  await ref.set({
    name: displayName,
    rating,
    comment,
    modelName: booking.modelName || "",
    status: "pending",
    createdAt: Timestamp.now(),
  });
  await notifyOwner(`Nouvel avis ${rating}/5 de ${displayName} a valider dans l'admin.`);
  return { success: true };
});

// Makes the fleet exactly the agency's nine official vehicles: adds the missing
// ones, corrects their model, and deletes every other vehicle. A vehicle that
// is on a confirmed/active booking is kept and reported instead of deleted.
exports.syncOfficialFleet = onCall(async (request) => {
  await requireAdmin(request);
  const norm = (v) => String(v || "").replace(/[^a-zA-Z0-9]/g, "").toUpperCase();
  const official = new Map(INITIAL_VEHICLES.map(([plate, modelId]) => [norm(plate), { plate, modelId }]));
  const snap = await db.collection("vehicles").get();
  const now = Timestamp.now();
  const removed = [];
  const kept = [];
  const seen = new Set();

  for (const doc of snap.docs) {
    const data = doc.data();
    const key = norm(data.registrationNumber || doc.id);
    const wanted = official.get(key);
    if (wanted && !seen.has(key) && doc.id === wanted.plate.replace(/[^a-zA-Z0-9]/g, "")) {
      seen.add(key);
      if (data.modelId !== wanted.modelId) {
        await doc.ref.set({ modelId: wanted.modelId, updatedAt: now }, { merge: true });
      }
      continue;
    }
    // Not official (or a duplicate record): delete unless a live booking uses it.
    const bookings = await db.collection("bookings").where("vehicleId", "==", doc.id).get();
    const inUse = bookings.docs.some((b) => ACTIVE_STATUSES.includes(b.data().status));
    if (inUse) {
      kept.push(data.registrationNumber || doc.id);
      continue;
    }
    await doc.ref.delete();
    removed.push(data.registrationNumber || doc.id);
  }

  await seedAgencyData();
  await db.collection("settings").doc("fleetSeed").set({ done: true, at: now }, { merge: true });
  return { success: true, removed, kept, total: INITIAL_VEHICLES.length };
});

exports.deleteVehicle = onCall(async (request) => {
  await requireAdmin(request);
  const vehicleId = cleanText(request.data?.vehicleId, 128);
  if (!vehicleId) fail("invalid-argument", "Véhicule invalide.");
  const ref = db.collection("vehicles").doc(vehicleId);
  if (!(await ref.get()).exists) fail("not-found", "Véhicule introuvable.");
  const inUse = await db.collection("bookings")
    .where("vehicleId", "==", vehicleId)
    .where("status", "in", ["confirmed", "active"])
    .limit(1)
    .get();
  if (!inUse.empty) {
    fail("failed-precondition", "Ce véhicule a une réservation confirmée ou en cours. Terminez ou annulez-la d'abord.");
  }
  await ref.delete();
  return { success: true, vehicleId };
});

exports.updateModelDetails = onCall(async (request) => {
  await requireAdmin(request);
  const data = request.data || {};
  const modelId = cleanText(data.modelId, 60);
  if (!modelId) fail("invalid-argument", "Modèle invalide.");
  const patch = {};
  if (data.dailyRateMad !== undefined) {
    const rate = Number(data.dailyRateMad);
    if (!Number.isFinite(rate) || rate < 200 || rate > 20000) {
      fail("invalid-argument", "Le tarif doit être compris entre 200 et 20 000 MAD par jour.");
    }
    patch.dailyRateMad = rate;
  }
  if (typeof data.isPublished === "boolean") patch.isPublished = data.isPublished;
  if (data.fuel !== undefined) patch.fuel = cleanText(data.fuel, 40);
  if (data.transmission !== undefined) patch.transmission = cleanText(data.transmission, 40);
  if (data.description !== undefined) patch.description = cleanText(data.description, 600);
  if (data.seats !== undefined) {
    const seats = Number(data.seats);
    if (!Number.isInteger(seats) || seats < 1 || seats > 9) fail("invalid-argument", "Nombre de places invalide.");
    patch.seats = seats;
  }
  const known = PUBLIC_MODELS.find((m) => m.id === modelId);
  const ref = db.collection("carModels").doc(modelId);
  const snap = await ref.get();
  if (!snap.exists && !known) fail("not-found", "Modèle introuvable.");
  // A model that was never initialised still gets its basic identity.
  if (!snap.exists || snap.data().name === undefined) Object.assign(patch, { name: known?.name ?? modelId, bodyType: known?.bodyType ?? null });
  patch.updatedAt = Timestamp.now();
  await ref.set(patch, { merge: true });
  return { success: true, modelId };
});

exports.updateModelPricing = onCall(async (request) => {
  await requireAdmin(request);
  const modelId = cleanText(request.data?.modelId, 60);
  const dailyRateMad = Number(request.data?.dailyRateMad);
  if (!PUBLIC_MODELS.some((m) => m.id === modelId) || !Number.isFinite(dailyRateMad) || dailyRateMad < 200 || dailyRateMad > 20000) {
    fail("invalid-argument", "Le tarif doit être compris entre 200 et 20 000 MAD par jour.");
  }
  await db.collection("carModels").doc(modelId).set({
    dailyRateMad, updatedAt: Timestamp.now(),
  }, { merge: true });
  return { success: true, modelId, dailyRateMad };
});


// ---------------------------------------------------------------------------
// Owner's vehicle register: operational details, compliance dates and service log.
// ---------------------------------------------------------------------------
exports.listAdminVehicleRegister = onCall(async (request) => {
  await requireAdmin(request);
  const [vehiclesSnap, modelsSnap, servicesSnap] = await Promise.all([
    db.collection("vehicles").orderBy("registrationNumber").get(),
    db.collection("carModels").get(),
    db.collection("vehicleServiceRecords").orderBy("serviceDate", "desc").limit(500).get(),
  ]);
  const models = new Map(modelsSnap.docs.map((d) => [d.id, d.data().name || d.id]));
  const services = new Map();
  for (const doc of servicesSnap.docs) {
    const item = serializeCallable({ id: doc.id, ...doc.data() });
    const rows = services.get(item.vehicleId) || [];
    rows.push(item);
    services.set(item.vehicleId, rows);
  }
  return {
    vehicles: vehiclesSnap.docs.map((doc) => {
      const v = doc.data();
      return serializeCallable({
        id: doc.id, ...v,
        modelName: models.get(v.modelId) || v.modelId,
        serviceHistory: services.get(doc.id) || [],
      });
    }),
  };
});

exports.updateVehicleRegister = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const vehicleId = cleanText(request.data?.vehicleId, 128);
  if (!vehicleId) fail("invalid-argument", "Véhicule invalide.");
  const ref = db.collection("vehicles").doc(vehicleId);
  const snap = await ref.get();
  if (!snap.exists) fail("not-found", "Véhicule introuvable.");
  const allowed = [
    "vin", "engineNumber", "year", "firstRegistrationDate", "color", "fuel", "transmission", "powerFiscal", "currentMileage",
    "purchaseDate", "purchasePriceMad", "insuranceProvider", "insuranceAgencyContact", "insurancePolicyNumber", "insuranceStartDate",
    "insuranceExpiry", "lastTechnicalInspectionDate", "technicalInspectionExpiry", "vignetteExpiry",
    "registrationCardNumber", "lastServiceDate", "lastOilChangeDate", "lastOilChangeMileage", "nextServiceDate",
    "nextServiceMileage", "tireCondition", "batteryDate", "parkingLocation", "notes",
  ];
  const patch = {};
  for (const key of allowed) {
    if (request.data[key] === undefined) continue;
    if (["year", "currentMileage", "nextServiceMileage", "lastOilChangeMileage", "powerFiscal"].includes(key)) {
      const value = Number(request.data[key]);
      if (!Number.isInteger(value) || value < 0 || value > 100000000) fail("invalid-argument", "Valeur numérique invalide : " + key);
      patch[key] = value;
    } else if (key === "purchasePriceMad") {
      const value = Number(request.data[key]);
      if (!Number.isFinite(value) || value < 0 || value > 100000000) fail("invalid-argument", "Prix d'achat invalide.");
      patch[key] = value;
    } else {
      patch[key] = cleanText(request.data[key], key === "notes" ? 1500 : 180);
    }
  }
  const status = cleanText(request.data?.status, 24);
  if (status) {
    if (!["available", "maintenance", "unavailable"].includes(status)) fail("invalid-argument", "État du véhicule invalide.");
    patch.status = status;
  }
  patch.updatedAt = Timestamp.now();
  patch.updatedBy = admin.uid;
  await ref.set(patch, { merge: true });
  return { success: true, vehicleId };
});

exports.addVehicleServiceRecord = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const vehicleId = cleanText(request.data?.vehicleId, 128);
  const description = cleanText(request.data?.description, 240);
  const serviceDate = parseDate(request.data?.serviceDate, "date d'intervention");
  const costMad = Number(request.data?.costMad ?? 0);
  const mileage = request.data?.mileage == null ? null : Number(request.data.mileage);
  if (!vehicleId || !description || !Number.isFinite(costMad) || costMad < 0 || costMad > 10000000 ||
      (mileage != null && (!Number.isInteger(mileage) || mileage < 0))) {
    fail("invalid-argument", "Informations d'intervention invalides.");
  }
  const vehicleRef = db.collection("vehicles").doc(vehicleId);
  const vehicle = await vehicleRef.get();
  if (!vehicle.exists) fail("not-found", "Véhicule introuvable.");
  const ref = await db.collection("vehicleServiceRecords").add({
    vehicleId,
    registrationNumber: vehicle.data().registrationNumber,
    modelId: vehicle.data().modelId,
    description,
    costMad,
    mileage,
    serviceDate: Timestamp.fromDate(serviceDate),
    createdBy: admin.uid,
    createdAt: Timestamp.now(),
  });
  const patch = { lastServiceDate: serviceDate.toISOString().slice(0, 10), updatedAt: Timestamp.now() };
  if (mileage != null) patch.currentMileage = mileage;
  await vehicleRef.set(patch, { merge: true });
  return { success: true, serviceRecordId: ref.id };
});

// ---------------------------------------------------------------------------
// Invoices: permanent archive and owner-created invoice documents.
// ---------------------------------------------------------------------------
exports.listAdminInvoices = onCall(async (request) => {
  await requireAdmin(request);
  const snap = await db.collection("invoices").orderBy("createdAt", "desc").limit(500).get();
  return { invoices: snap.docs.map((doc) => serializeCallable({ id: doc.id, ...doc.data() })) };
});

exports.createAdminInvoice = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const data = request.data || {};
  const clientName = cleanText(data.clientName, 180);
  const clientIce = cleanText(data.clientIce, 40);
  const invoiceDate = parseDate(data.invoiceDate, "facture");
  const paymentMethod = cleanText(data.paymentMethod, 40) || "VIREMENT";
  const notes = cleanText(data.notes, 1000);
  const bookingId = cleanText(data.bookingId, 128) || null;
  const vatRate = Number(data.vatRate ?? 20);
  if (!clientName || !Number.isFinite(vatRate) || vatRate < 0 || vatRate > 100) {
    fail("invalid-argument", "Client ou taux de TVA invalide.");
  }
  if (bookingId) {
    const existing = await db.collection("invoices").where("bookingId", "==", bookingId).limit(1).get();
    if (!existing.empty) return serializeCallable({ id: existing.docs[0].id, ...existing.docs[0].data(), alreadyExists: true });
  }
  const rawItems = Array.isArray(data.items) ? data.items.slice(0, 20) : [];
  if (rawItems.length === 0) fail("invalid-argument", "Ajoutez au moins une ligne à la facture.");
  const items = rawItems.map((item) => {
    const description = cleanText(item?.description, 180);
    const quantity = Number(item?.quantity ?? 1);
    const unitPriceMad = Number(item?.unitPriceMad ?? 0);
    if (!description || !Number.isFinite(quantity) || quantity <= 0 || quantity > 100000 ||
        !Number.isFinite(unitPriceMad) || unitPriceMad < 0 || unitPriceMad > 10000000) {
      fail("invalid-argument", "Ligne de facture invalide.");
    }
    return { description, quantity, unitPriceMad, totalMad: Math.round(quantity * unitPriceMad * 100) / 100 };
  });
  const subtotalMad = Math.round(items.reduce((sum, item) => sum + item.totalMad, 0) * 100) / 100;
  const vatMad = Math.round(subtotalMad * vatRate) / 100;
  const totalMad = Math.round((subtotalMad + vatMad) * 100) / 100;
  const year = invoiceDate.getUTCFullYear();
  const counterRef = db.collection("settings").doc("invoiceCounter-" + year);
  const invoiceRef = db.collection("invoices").doc();
  let invoiceNumber = "";
  await db.runTransaction(async (transaction) => {
    const counter = await transaction.get(counterRef);
    const next = (counter.exists ? Number(counter.data().value || 0) : 0) + 1;
    invoiceNumber = "H-" + String(next).padStart(2, "0") + "/" + year;
    transaction.set(counterRef, { value: next, updatedAt: Timestamp.now() }, { merge: true });
    transaction.create(invoiceRef, {
      invoiceNumber, invoiceDate: invoiceDate.toISOString().slice(0, 10),
      clientName, clientIce, bookingId, items, subtotalMad, vatRate, vatMad, totalMad,
      paymentMethod, notes, createdBy: admin.uid, createdAt: Timestamp.now(),
    });
  });
  const saved = await invoiceRef.get();
  return serializeCallable({ id: saved.id, ...saved.data() });
});
