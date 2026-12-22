const { randomBytes, createHash } = require("node:crypto");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { setGlobalOptions } = require("firebase-functions/v2");
const { defineSecret } = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const OAG_FLIGHT_API_KEY = defineSecret("OAG_FLIGHT_API_KEY");

initializeApp();
// App Check enforcement is staged until web/mobile production providers are registered and verified.
setGlobalOptions({ region: "europe-west1", maxInstances: 10, enforceAppCheck: false });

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

const DEFAULT_RENTAL_DISCOUNTS = [
  { minDays: 7, percent: 5, enabled: true },
  { minDays: 14, percent: 10, enabled: true },
  { minDays: 30, percent: 15, enabled: true },
];

async function readAirportServicePricing() {
  const snap = await db.collection("settings").doc("airportServicePricing").get();
  const data = snap.exists ? snap.data() : {};
  return {
    dayPriceMad: Math.max(0, Number(data.dayPriceMad ?? 250)),
    nightPriceMad: Math.max(0, Number(data.nightPriceMad ?? 350)),
    dayStartsAt: cleanText(data.dayStartsAt, 5) || "08:00",
    nightStartsAt: cleanText(data.nightStartsAt, 5) || "22:00",
  };
}
async function readRentalDiscounts() {
  const snap = await db.collection("settings").doc("rentalPricing").get();
  const raw = snap.exists && Array.isArray(snap.data().discountTiers) ? snap.data().discountTiers : DEFAULT_RENTAL_DISCOUNTS;
  return raw.map((tier) => ({ minDays: Number(tier.minDays), percent: Number(tier.percent), enabled: tier.enabled !== false }))
    .filter((tier) => Number.isInteger(tier.minDays) && tier.minDays >= 2 && Number.isFinite(tier.percent) && tier.percent >= 0 && tier.percent <= 70 && tier.enabled)
    .sort((a, b) => b.minDays - a.minDays);
}

function quoteRental(dailyRateMad, days, tiers) {
  const subtotalMad = Math.round(dailyRateMad * days);
  const tier = tiers.find((item) => days >= item.minDays);
  const discountPercent = tier?.percent ?? 0;
  const discountMad = Math.round(subtotalMad * discountPercent / 100);
  return { rentalDays: days, dailyRateMad, subtotalMad, discountPercent, discountMad, estimatedTotalMad: Math.max(0, subtotalMad - discountMad), currency: "MAD" };
}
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

 
// Server-side throttling. Only a one-way IP hash is persisted; raw IP addresses
// are never stored. The counter is transactionally updated to avoid races.
async function enforceRateLimit(request, scope, maxRequests, windowMs) {
  const forwarded = request.rawRequest?.ip
    || request.rawRequest?.headers?.["x-forwarded-for"]?.split(",")[0]?.trim()
    || "unknown";
  const key = createHash("sha256").update(scope + ":" + forwarded).digest("hex");
  const ref = db.collection("_rateLimits").doc(key);
  const now = Date.now();
  await db.runTransaction(async (transaction) => {
    const snap = await transaction.get(ref);
    const current = snap.exists ? snap.data() : {};
    const active = Number(current.windowStart || 0) + windowMs > now;
    const count = active ? Number(current.count || 0) : 0;
    if (count >= maxRequests) {
      fail("resource-exhausted", "Trop de tentatives. Veuillez réessayer dans quelques minutes.");
    }
    transaction.set(ref, {
      scope,
      windowStart: active ? current.windowStart : now,
      count: count + 1,
      updatedAt: Timestamp.now(),
      expiresAt: Timestamp.fromMillis(now + 24 * 60 * 60 * 1000),
    });
  });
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

function parseTime(value, field, fallback, closeHour = CLOSE_HOUR, openHour = OPEN_HOUR) {
  const raw = value === undefined || value === null || value === "" ? fallback : value;
  const m = typeof raw === "string" ? /^(\d{2}):(\d{2})$/.exec(raw) : null;
  if (!m) fail("invalid-argument", `Heure invalide: ${field}.`);
  const minutes = Number(m[1]) * 60 + Number(m[2]);
  const maxMinutes = openHour === 0 && closeHour === 23 ? 1439 : closeHour * 60;
  if (Number(m[2]) > 59 || minutes < openHour * 60 || minutes > maxMinutes) {
    fail("invalid-argument", `L'heure de ${field} doit être entre ${String(openHour).padStart(2,"0")}h00 et ${openHour === 0 && closeHour === 23 ? "23h59" : String(closeHour).padStart(2,"0") + "h00"}.`);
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

async function requireAdmin(request) {
  if (!request.auth) fail("unauthenticated", "Connexion administrateur requise.");
  if (process.env.REQUIRE_ADMIN_VERIFIED_EMAIL === "true" && request.auth.token.email_verified !== true) {
    fail("permission-denied", "Veuillez vérifier l'adresse e-mail de votre compte administrateur.");
  }
  if (process.env.REQUIRE_ADMIN_MFA === "true" && !request.auth.token.firebase?.sign_in_second_factor) {
    fail("permission-denied", "Une authentification multifacteur est requise pour ce compte.");
  }
  const snap = await db.collection("admins").doc(request.auth.uid).get();
  if (!snap.exists || snap.data().enabled !== true) {
    fail("permission-denied", "Ce compte n'a pas les droits administrateur.");
  }
  // Audit access without logging customer data or authentication tokens.
  console.info("admin_callable_access", {
    uid: request.auth.uid,
    endpoint: request.rawRequest?.url?.split("/").pop() || "callable",
  });
  return { uid: request.auth.uid, ...snap.data() };
}

function makeTrackingCode() {
  return `AND-${randomBytes(16).toString("hex").toUpperCase()}`;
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

async function findConflicts(transaction, vehicleId, startDate, endDate, excludeBookingId = null) {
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
    if (excludeBookingId && doc.id === excludeBookingId) return false;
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
  await enforceRateLimit(request, "availability", 30, 60 * 1000);
  const startDay = parseDate(request.data?.startDate, "départ");
  const endDay = parseDate(request.data?.endDate, "retour");
  if (dayCount(startDay, endDay) < 1) fail("invalid-argument", "Période invalide.");
  const airportPickup = request.data?.airportPickup === true;
  const start = withTime(startDay, parseTime(request.data?.startTime, "départ", DEFAULT_START_TIME, airportPickup ? 23 : CLOSE_HOUR, airportPickup ? 0 : OPEN_HOUR).minutes);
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

exports.getPublicRentalPricing = onCall(async () => ({
  discountTiers: await readRentalDiscounts(),
  airportServicePricing: await readAirportServicePricing(),
}));

exports.lookupAirportFlight = onCall({ secrets: [OAG_FLIGHT_API_KEY] }, async (request) => {
  await enforceRateLimit(request, "flight-lookup", 10, 15 * 60 * 1000);
  const flightNumber = cleanText(request.data?.flightNumber, 16).toUpperCase().replace(/\s+/g, "");
  if (!/^[A-Z]{2,3}[0-9]{1,4}[A-Z]?$/.test(flightNumber)) {
    fail("invalid-argument", "Numéro de vol invalide. Exemple : AT205.");
  }

  const key = OAG_FLIGHT_API_KEY.value();
  if (!key) {
    fail("failed-precondition", "La recherche des vols n'est pas encore configurée.");
  }

  const match = /^([A-Z]{2,3})([0-9]{1,4})([A-Z]?)$/.exec(flightNumber);
  const carrierCode = match[1];
  const numericFlight = match[2];
  const suffix = match[3];

  // OAG Flight Info v2 requires an arrival/departure date range. Query one
  // bounded 31-day window and let OAG filter by carrier, flight and CMN.
  const localToday = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Casablanca", year: "numeric", month: "2-digit", day: "2-digit",
  }).format(new Date());
  const from = new Date(`${localToday}T00:00:00.000Z`);
  const to = new Date(from.getTime() + 30 * 86400000);
  const toDate = to.toISOString().slice(0, 10);

  const url = new URL("https://api.oag.com/flight-instances/");
  url.searchParams.set("CarrierCode", carrierCode);
  url.searchParams.set("FlightNumber", numericFlight);
  url.searchParams.set("ArrivalAirport", "CMN");
  url.searchParams.set("ArrivalDateTime", `${localToday}/${toDate}`);
  url.searchParams.set("CodeType", "IATA");
  url.searchParams.set("Limit", "10");
  url.searchParams.set("version", "v2");

  let response;
  let payload;
  try {
    response = await fetch(url, {
      headers: { "Subscription-Key": key, "Accept": "application/json" },
      signal: AbortSignal.timeout(15000),
    });
    const body = await response.text();
    try { payload = JSON.parse(body); } catch (_) { payload = { raw: body.slice(0, 500) }; }
  } catch (error) {
    logger.error("OAG Flight Info request failed", {
      flightNumber, message: String(error?.message || error),
    });
    fail("unavailable", "Le service de vols est momentanément inaccessible. Réessayez.");
  }

  if (!response.ok) {
    const providerMessage = payload?.detail || payload?.title || payload?.message || "Erreur du fournisseur";
    logger.error("OAG Flight Info returned an error", {
      flightNumber, httpStatus: response.status, providerMessage,
    });
    if (response.status === 401 || response.status === 403) {
      fail("failed-precondition", "La clé OAG ou son abonnement Flight Info v2 n'est pas autorisé. Vérifiez votre abonnement OAG.");
    }
    if (response.status === 429) {
      fail("resource-exhausted", "La limite de recherches OAG a été atteinte. Réessayez plus tard.");
    }
    fail("unavailable", `OAG ne peut pas rechercher ce vol pour le moment (HTTP ${response.status}).`);
  }

  const rows = Array.isArray(payload?.data) ? payload.data : [];
  const nowParts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Casablanca", year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", hourCycle: "h23",
  }).formatToParts(new Date());
  const nowMap = Object.fromEntries(nowParts.map((part) => [part.type, part.value]));
  const nowLocal = `${nowMap.year}-${nowMap.month}-${nowMap.day}T${nowMap.hour}:${nowMap.minute}`;

  // OAG v2 returns local times as HHMM (for example, "0925"), not
  // HH:mm. Normalize before comparing with Casablanca local time and before
  // returning the value to Flutter.
  const normalizeOagTime = (value) => {
    const raw = String(value ?? "").trim();
    if (/^\d{4}$/.test(raw)) return `${raw.slice(0, 2)}:${raw.slice(2, 4)}`;
    if (/^\d{2}:\d{2}$/.test(raw)) return raw;
    return null;
  };

  const normalizeOagDate = (...values) => {
    for (const value of values) {
      if (typeof value !== "string") continue;
      const raw = value.trim();
      const match = /^(\d{4}-\d{2}-\d{2})/.exec(raw);
      if (match) return match[1];
    }
    return null;
  };

  // OAG v2 documents arrival.date.local (YYYY-MM-DD) next to arrival.time.local
  // (HHMM). Date-only / ISO timestamp variants are accepted too.
  const rowArrivalDate = (row) => normalizeOagDate(
    row.arrival?.date?.local,
    row.arrival?.date?.utc,
    row.arrival?.date,
    row.arrival?.dateUtc,
    row.arrival?.scheduledTime?.local,
    row.arrival?.scheduledTime,
  );

  const candidates = rows.map((row) => ({
    row,
    arrivalDate: rowArrivalDate(row),
    arrivalLocalTime: normalizeOagTime(row.arrival?.time?.local),
  })).filter(({ row, arrivalDate, arrivalLocalTime }) => {
    const carrier = String(row.carrier?.iata || "").toUpperCase();
    const number = String(row.flightNumber ?? "").replace(/^0+/, "");
    const requestedNumber = numericFlight.replace(/^0+/, "");
    const arrivalAirport = String(row.arrival?.airport?.iata || "").toUpperCase();
    const rowSuffix = String(row.serviceSuffix || "").toUpperCase();
    const designatorMatch = carrier === carrierCode && number === requestedNumber &&
      (!suffix || rowSuffix === suffix);
    return designatorMatch && arrivalAirport === "CMN" &&
      typeof arrivalDate === "string" && arrivalLocalTime !== null &&
      `${arrivalDate}T${arrivalLocalTime}` >= nowLocal;
  }).sort((a, b) => {
    const aTime = `${a.arrivalDate}T${a.arrivalLocalTime}`;
    const bTime = `${b.arrivalDate}T${b.arrivalLocalTime}`;
    return aTime.localeCompare(bTime);
  });

  const candidate = candidates[0];
  if (!candidate) {
    // Say WHICH stage dropped the flight, without logging customer data or the key.
    const withoutDate = rows.filter((row) => rowArrivalDate(row) === null).length;
    const withoutTime = rows.filter((row) => normalizeOagTime(row.arrival?.time?.local) === null).length;
    logger.warn("OAG lookup produced no usable arrival", {
      flightNumber,
      rowCount: rows.length,
      rowsWithoutArrivalDate: withoutDate,
      rowsWithoutArrivalTime: withoutTime,
      firstRowArrivalKeys: rows[0]?.arrival ? Object.keys(rows[0].arrival) : null,
      firstRowArrivalDateType: rows[0]?.arrival?.date === undefined ? "missing" : typeof rows[0].arrival.date,
    });
    if (rows.length > 0 && withoutDate === rows.length) {
      return {
        configured: true, found: false, reason: "provider_missing_arrival_date",
        message: "Le fournisseur de vols a trouvé ce vol mais n'a pas indiqué sa date d'arrivée. Contactez l'agence pour confirmer votre arrivée.",
      };
    }
    return {
      configured: true, found: false, reason: rows.length === 0 ? "no_schedule" : "no_future_arrival",
      message: "Aucune arrivée future de ce vol vers Casablanca n'a été trouvée dans les 30 prochains jours. Vérifiez le numéro ou réessayez plus tard.",
    };
  }

  const flight = candidate.row;
  const arrivalDate = candidate.arrivalDate;
  const arrivalLocalTime = candidate.arrivalLocalTime;
  return {
    configured: true,
    found: true,
    flightNumber: `${flight.carrier?.iata || carrierCode}${flight.flightNumber ?? numericFlight}${flight.serviceSuffix || ""}`,
    airline: flight.carrier?.name || flight.carrier?.iata || carrierCode,
    flightStatus: flight.statusDetails?.[0]?.state || "Scheduled",
    departureIata: flight.departure?.airport?.iata || null,
    departureAirport: flight.departure?.airport?.iata || null,
    arrivalAirport: "Aéroport Mohammed V",
    arrivalIata: "CMN",
    arrivalDate,
    arrivalLocalTime,
    arrivalTerminal: flight.arrival?.terminal || null,
    scheduledArrival: `${arrivalDate}T${arrivalLocalTime}`,
    estimatedArrival: flight.statusDetails?.[0]?.arrival?.estimatedTime?.inGate?.local || null,
    actualArrival: flight.statusDetails?.[0]?.arrival?.actualTime?.inGate?.local || null,
    dataSource: "OAG Flight Info API v2",
    checkedAt: new Date().toISOString(),
  };
});

exports.updateAirportServicePricing = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const dayPriceMad = Number(request.data?.dayPriceMad);
  const nightPriceMad = Number(request.data?.nightPriceMad);
  const dayStartsAt = cleanText(request.data?.dayStartsAt, 5) || "08:00";
  const nightStartsAt = cleanText(request.data?.nightStartsAt, 5) || "22:00";
  const validTime = (value) => /^([01]\d|2[0-3]):[0-5]\d$/.test(value);
  const dayStartMinutes = Number(dayStartsAt.slice(0, 2)) * 60 + Number(dayStartsAt.slice(3, 5));
  const nightStartMinutes = Number(nightStartsAt.slice(0, 2)) * 60 + Number(nightStartsAt.slice(3, 5));
  if (!Number.isFinite(dayPriceMad) || dayPriceMad < 0 || dayPriceMad > 20000 || !Number.isFinite(nightPriceMad) || nightPriceMad < 0 || nightPriceMad > 20000 || !validTime(dayStartsAt) || !validTime(nightStartsAt) || dayStartMinutes >= nightStartMinutes) {
    fail("invalid-argument", "Le début du jour doit être avant le début de la nuit, avec deux tarifs valides.");
  }
  const pricing = { dayPriceMad, nightPriceMad, dayStartsAt, nightStartsAt, updatedAt: Timestamp.now(), updatedBy: admin.uid };
  await db.collection("settings").doc("airportServicePricing").set(pricing, { merge: true });
  return { success: true, airportServicePricing: pricing };
});

exports.submitBookingRequest = onCall(async (request) => {
  await enforceRateLimit(request, "booking-submit", 5, 15 * 60 * 1000);
  const data = request.data || {};
  const modelId = cleanText(data.modelId, 60);
  const customerName = cleanText(data.customerName, 100);
  const phone = normalizePhone(data.phone);
  const city = cleanText(data.city, 100);
  const address = cleanText(data.address, 240);
  const deliveryLocation = cleanText(data.deliveryLocation, 100);
  const isAirportDelivery = deliveryLocation === "Aéroport Mohammed V";
  const flightNumber = cleanText(data.flightNumber, 16).toUpperCase();
  const flightArrivalDateTime = cleanText(data.flightArrivalDateTime, 50);
  const flightInfo = data.flightInfo && typeof data.flightInfo === "object" ? data.flightInfo : null;

  if (!PUBLIC_MODELS.some((m) => m.id === modelId)) fail("invalid-argument", "Modèle de voiture invalide.");
  if (customerName.length < 2) fail("invalid-argument", "Veuillez renseigner votre nom complet.");
  if (!/^\+?[0-9]{8,15}$/.test(phone)) fail("invalid-argument", "Numéro de téléphone invalide.");
  if (!city) fail("invalid-argument", "Veuillez renseigner votre ville au Maroc.");
  if (address.length < 5) fail("invalid-argument", "Veuillez renseigner votre adresse complète au Maroc.");
  if (!deliveryLocation) fail("invalid-argument", "Lieu de livraison requis.");

  const startDay = parseDate(data.startDate, "départ");
  const endDay = parseDate(data.endDate, "retour");
  const arrivalClock = isAirportDelivery ? /T(\d{2}:\d{2})/.exec(flightArrivalDateTime)?.[1] : null;
  if (isAirportDelivery && (!flightNumber || !flightArrivalDateTime || !arrivalClock || !flightInfo?.flightNumber)) {
    fail("invalid-argument", "Vérifiez votre numéro de vol avant de demander une prise en charge à l’aéroport.");
  }
  if (isAirportDelivery && !flightArrivalDateTime.startsWith(data.startDate)) {
    fail("invalid-argument", "La date d’arrivée du vol doit correspondre au jour de début de location.");
  }
  const startT = parseTime(isAirportDelivery ? arrivalClock : data.startTime, "départ", DEFAULT_START_TIME, isAirportDelivery ? 23 : CLOSE_HOUR, isAirportDelivery ? 0 : OPEN_HOUR);
  const endT = parseTime(data.endTime, "retour", DEFAULT_END_TIME, RETURN_CLOSE_HOUR);
  const start = withTime(startDay, startT.minutes);
  const end = withTime(endDay, endT.minutes);
  const cin = cleanText(data.cin, 20).toUpperCase().replace(/\s/g, "");
  if (!/^[A-Z0-9]{4,14}$/.test(cin)) fail("invalid-argument", "Numéro de CIN invalide (lettres et chiffres, sans espaces).");
  const identity = { city, cin, address };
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
  if (!Number.isFinite(dailyRateMad) || dailyRateMad < 200) fail("failed-precondition", "Le tarif de ce modèle n'est pas encore configuré. Contactez l'agence.");
  const quote = quoteRental(dailyRateMad, days, await readRentalDiscounts());
  let airportServicePriceMad = 0;
  let airportArrivalPeriod = null;
  if (isAirportDelivery) {
    if (!flightArrivalDateTime || Number.isNaN(new Date(flightArrivalDateTime).getTime())) fail("invalid-argument", "Indiquez la date et l’heure d’arrivée à l’aéroport.");
    const arrival = new Date(flightArrivalDateTime);
    const localTimeMatch = /T(\d{2}):(\d{2})/.exec(flightArrivalDateTime);
    const localClock = localTimeMatch
      ? Number(localTimeMatch[1]) * 60 + Number(localTimeMatch[2])
      : (() => { const parts = new Intl.DateTimeFormat("en-GB", { timeZone: "Africa/Casablanca", hour: "2-digit", minute: "2-digit", hourCycle: "h23" }).format(arrival).split(":"); return Number(parts[0]) * 60 + Number(parts[1]); })();
    const pricing = await readAirportServicePricing();
    const dayStart = Number(pricing.dayStartsAt.slice(0, 2)) * 60 + Number(pricing.dayStartsAt.slice(3, 5));
    const nightStart = Number(pricing.nightStartsAt.slice(0, 2)) * 60 + Number(pricing.nightStartsAt.slice(3, 5));
    const isDay = dayStart < nightStart ? localClock >= dayStart && localClock < nightStart : localClock >= dayStart || localClock < nightStart;
    airportArrivalPeriod = isDay ? "day" : "night";
    airportServicePriceMad = isDay ? pricing.dayPriceMad : pricing.nightPriceMad;
  }
  const finalQuote = { ...quote, rentalEstimatedTotalMad: quote.estimatedTotalMad, airportServicePriceMad, airportArrivalPeriod, estimatedTotalMad: quote.estimatedTotalMad + airportServicePriceMad };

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
      city,
      deliveryLocation,
      deliveryType: ["Mohammedia", "Aïn Harrouda", "Zenata", "Mansouria"].includes(deliveryLocation)
        ? "local_free"
        : deliveryLocation === "Aéroport Mohammed V" ? "airport_paid" : "other_on_request",
      flightNumber: isAirportDelivery ? flightNumber : null,
      flightArrivalDateTime: isAirportDelivery ? flightArrivalDateTime : null,
      flightInfo: isAirportDelivery ? serializeCallable(flightInfo) : null,
      airportServicePriceMad,
      airportArrivalPeriod,
      ...identity,
      startDate: Timestamp.fromDate(startDay),
      endDate: Timestamp.fromDate(endDay),
      startTime: startT.text,
      endTime: endT.text,
      rentalDays: days,
      dailyRateMad,
      ...finalQuote,
      status: "pending_review",
      vehicleId: null,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
      source: "website",
    });
  });

  return {
    success: true,
    trackingCode,
    status: "pending_review",
    modelName: model.name,
    startDate: data.startDate,
    endDate: data.endDate,
    startTime: startT.text,
    endTime: endT.text,
    ...finalQuote,
  };
});

exports.lookupBooking = onCall(async (request) => {
  await enforceRateLimit(request, "booking-lookup", 8, 15 * 60 * 1000);
  const code = cleanText(request.data?.trackingCode, 40).toUpperCase();
  const phone = normalizePhone(request.data?.phone);
  if (!/^AND-(?:[A-F0-9]{8}|[A-F0-9]{32})$/.test(code) || !/^\+?[0-9]{8,15}$/.test(phone)) {
    fail("invalid-argument", "Code de suivi ou téléphone invalide.");
  }
  const snap = await db.collection("bookings").where("trackingCode", "==", code).limit(1).get();
  if (snap.empty || snap.docs[0].data().phoneLookup !== phone) {
    fail("not-found", "Aucune réservation trouvée avec ces informations.");
  }
  const bookingDoc = snap.docs[0];
  const b = bookingDoc.data();
  const reviewSnap = await db.collection("reviews").doc(bookingDoc.id).get();
  return {
    trackingCode: b.trackingCode,
    modelName: b.modelName,
    startDate: b.startDate.toDate().toISOString().slice(0, 10),
    endDate: b.endDate.toDate().toISOString().slice(0, 10),
    status: b.status,
    estimatedTotalMad: b.estimatedTotalMad,
    subtotalMad: b.subtotalMad,
    discountPercent: b.discountPercent ?? 0,
    discountMad: b.discountMad ?? 0,
    customerSignatureAt: b.customerSignatureAt != null,
    reviewStatus: reviewSnap.exists ? reviewSnap.data().status : null,
    currency: b.currency,
    deliveryLocation: b.deliveryLocation,
    flightNumber: b.flightNumber ?? null,
    flightArrivalDateTime: b.flightArrivalDateTime ?? null,
    flightInfo: b.flightInfo ?? null,
    airportServicePriceMad: b.airportServicePriceMad ?? 0,
    airportArrivalPeriod: b.airportArrivalPeriod ?? null,
    canExtend: ["confirmed", "active"].includes(b.status) && Boolean(b.vehicleId),
  };
});

exports.requestBookingExtension = onCall(async (request) => {
  const code = cleanText(request.data?.trackingCode, 40).toUpperCase();
  const phone = normalizePhone(request.data?.phone);
  const newEndDate = parseDate(request.data?.newEndDate, "nouvelle date de retour");
  const today = new Date();
  today.setUTCHours(0, 0, 0, 0);
  if (newEndDate < today) fail("invalid-argument", "La nouvelle date de retour ne peut pas être dans le passé.");
  if (!/^AND-(?:[A-F0-9]{8}|[A-F0-9]{32})$/.test(code) || !/^\+?[0-9]{8,15}$/.test(phone)) fail("invalid-argument", "Code de suivi ou téléphone invalide.");
  const found = await db.collection("bookings").where("trackingCode", "==", code).limit(1).get();
  if (found.empty || found.docs[0].data().phoneLookup !== phone) fail("not-found", "Réservation introuvable.");
  const bookingRef = found.docs[0].ref;
  let updated;
  await db.runTransaction(async (transaction) => {
    const snap = await transaction.get(bookingRef);
    if (!snap.exists) fail("not-found", "Réservation introuvable.");
    const booking = snap.data();
    if (!["confirmed", "active"].includes(booking.status) || !booking.vehicleId) fail("failed-precondition", "Seules les locations confirmées ou en cours peuvent être prolongées.");
    const currentEnd = storedDateToDate(booking.endDate);
    if (!currentEnd || newEndDate <= new Date(Date.UTC(currentEnd.getUTCFullYear(), currentEnd.getUTCMonth(), currentEnd.getUTCDate()))) fail("invalid-argument", "La nouvelle date doit être après la date de retour actuelle.");
    const startWindow = bookingWindow(booking);
    const newEnd = withTime(newEndDate, parseTime(booking.endTime, "retour", DEFAULT_END_TIME, RETURN_CLOSE_HOUR).minutes);
    if (!startWindow || newEnd <= startWindow.end) fail("invalid-argument", "Nouvelle période invalide.");
    if (await findConflicts(transaction, booking.vehicleId, startWindow.start, newEnd, snap.id)) fail("failed-precondition", "Cette voiture n’est pas libre pour toute la prolongation. Choisissez une autre date ou contactez l’agence.");
    const startDay = storedDateToDate(booking.startDate);
    const days = dayCount(startDay, newEndDate);
    if (days > 90) fail("invalid-argument", "La durée maximale est de 90 jours.");
    const modelSnap = await transaction.get(db.collection("carModels").doc(booking.modelId));
    const dailyRateMad = Number(modelSnap.data()?.dailyRateMad ?? booking.dailyRateMad ?? 200);
    const quote = quoteRental(dailyRateMad, days, await readRentalDiscounts());
    const total = quote.estimatedTotalMad + Number(booking.airportServicePriceMad ?? 0);
    transaction.update(bookingRef, { endDate: Timestamp.fromDate(newEndDate), rentalDays: days, dailyRateMad, ...quote, rentalEstimatedTotalMad: quote.estimatedTotalMad, estimatedTotalMad: total, extensionUpdatedAt: Timestamp.now(), updatedAt: Timestamp.now() });
    updated = { endDate: newEndDate.toISOString().slice(0, 10), rentalDays: days, estimatedTotalMad: total };
  });
  return { success: true, ...updated };
});

exports.adminExtendBooking = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const bookingId = cleanText(request.data?.bookingId, 128);
  const newEndDate = parseDate(request.data?.newEndDate, "nouvelle date de retour");
  if (!bookingId) fail("invalid-argument", "Réservation invalide.");
  const today = new Date();
  today.setUTCHours(0, 0, 0, 0);
  if (newEndDate < today) fail("invalid-argument", "La nouvelle date de retour ne peut pas être dans le passé.");

  const bookingRef = db.collection("bookings").doc(bookingId);
  let updated;
  await db.runTransaction(async (transaction) => {
    const snap = await transaction.get(bookingRef);
    if (!snap.exists) fail("not-found", "Réservation introuvable.");
    const booking = snap.data();
    if (!["confirmed", "active"].includes(booking.status) || !booking.vehicleId) {
      fail("failed-precondition", "Seules les locations confirmées ou en cours avec un véhicule attribué peuvent être prolongées.");
    }
    const currentEnd = storedDateToDate(booking.endDate);
    if (!currentEnd || newEndDate <= new Date(Date.UTC(currentEnd.getUTCFullYear(), currentEnd.getUTCMonth(), currentEnd.getUTCDate()))) {
      fail("invalid-argument", "La nouvelle date doit être après la date de retour actuelle.");
    }
    const originalWindow = bookingWindow(booking);
    const newEnd = withTime(newEndDate, parseTime(booking.endTime, "retour", DEFAULT_END_TIME, RETURN_CLOSE_HOUR).minutes);
    if (!originalWindow || newEnd <= originalWindow.end) fail("invalid-argument", "Nouvelle période invalide.");

    // Recheck the entire expanded period inside the transaction. This includes
    // other confirmed/active rentals, the 2-hour turnaround, maintenance and
    // agency availability blocks. Exclude only this booking itself.
    if (await findConflicts(transaction, booking.vehicleId, originalWindow.start, newEnd, snap.id)) {
      fail("failed-precondition", "Prolongation impossible : ce véhicule est déjà réservé ou indisponible sur une partie de cette période.");
    }

    const startDay = storedDateToDate(booking.startDate);
    const days = dayCount(startDay, newEndDate);
    if (!startDay || days < 1 || days > 90) fail("invalid-argument", "La durée totale doit être comprise entre 1 et 90 jours.");
    const modelSnap = await transaction.get(db.collection("carModels").doc(booking.modelId));
    const dailyRateMad = Number(modelSnap.data()?.dailyRateMad ?? booking.dailyRateMad ?? 200);
    const quote = quoteRental(dailyRateMad, days, await readRentalDiscounts());
    const total = quote.estimatedTotalMad + Number(booking.airportServicePriceMad ?? 0);
    transaction.update(bookingRef, {
      endDate: Timestamp.fromDate(newEndDate),
      rentalDays: days,
      dailyRateMad,
      ...quote,
      rentalEstimatedTotalMad: quote.estimatedTotalMad,
      estimatedTotalMad: total,
      extensionUpdatedAt: Timestamp.now(),
      extensionUpdatedBy: admin.uid,
      updatedAt: Timestamp.now(),
    });
    updated = { endDate: newEndDate.toISOString().slice(0, 10), rentalDays: days, estimatedTotalMad: total };
  });
  return { success: true, bookingId, ...updated };
});

exports.listAdminBookings = onCall(async (request) => {
  await requireAdmin(request);
  const limit = Math.min(Math.max(Number(request.data?.limit) || 100, 1), 250);
  const snap = await db.collection("bookings").orderBy("createdAt", "desc").limit(limit).get();
  return {
    bookings: snap.docs.map((doc) => {
      const b = doc.data();
      const { customerSignatureBase64, ...safeBooking } = b;
      return serializeCallable({
        id: doc.id,
        ...safeBooking,
        hasCustomerSignature: Boolean(customerSignatureBase64),
        startDate: b.startDate?.toDate?.().toISOString().slice(0, 10) ?? b.startDate ?? null,
        endDate: b.endDate?.toDate?.().toISOString().slice(0, 10) ?? b.endDate ?? null,
      });
    }),
  };
});

exports.getAdminBookingContract = onCall(async (request) => {
  await requireAdmin(request);
  const bookingId = cleanText(request.data?.bookingId, 128);
  if (!bookingId) fail("invalid-argument", "Réservation invalide.");
  const snap = await db.collection("bookings").doc(bookingId).get();
  if (!snap.exists) fail("not-found", "Réservation introuvable.");
  const b = snap.data();
  return serializeCallable({
    id: snap.id,
    ...b,
    startDate: b.startDate?.toDate?.().toISOString().slice(0, 10) ?? b.startDate ?? null,
    endDate: b.endDate?.toDate?.().toISOString().slice(0, 10) ?? b.endDate ?? null,
  });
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
    let chosenVehicleId = null;
    if (nextStatus === "confirmed") {
      const win = bookingWindow(booking);
      if (!win) fail("failed-precondition", "Dates de la demande invalides.");
      const start = win.start;
      const end = win.end;
      // Confirmation is always automatic: never accept a manually supplied vehicle ID.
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

exports.updateRentalDiscounts = onCall(async (request) => {
  await requireAdmin(request);
  const input = request.data?.discountTiers;
  if (!Array.isArray(input) || input.length > 12) fail("invalid-argument", "Configurez au maximum 12 paliers.");
  const tiers = input.map((tier) => ({ minDays: Number(tier.minDays), percent: Number(tier.percent), enabled: tier.enabled !== false }));
  const seen = new Set();
  for (const tier of tiers) {
    if (!Number.isInteger(tier.minDays) || tier.minDays < 2 || tier.minDays > 90 || !Number.isFinite(tier.percent) || tier.percent < 0 || tier.percent > 70 || seen.has(tier.minDays)) fail("invalid-argument", "Durée unique de 2 à 90 jours et remise entre 0 et 70 % requises.");
    seen.add(tier.minDays);
  }
  tiers.sort((a, b) => a.minDays - b.minDays);
  await db.collection("settings").doc("rentalPricing").set({ discountTiers: tiers, updatedAt: Timestamp.now(), updatedBy: request.auth.uid }, { merge: true });
  return { success: true, discountTiers: tiers };
});

exports.listAdminRentalPricing = onCall(async (request) => {
  await requireAdmin(request);
  const snap = await db.collection("settings").doc("rentalPricing").get();
  return { discountTiers: await readRentalDiscounts(), airportServicePricing: await readAirportServicePricing(), configured: snap.exists };
});

exports.listPublicReviews = onCall(async () => {
  const snap = await db.collection("reviews").orderBy("createdAt", "desc").limit(50).get();
  const reviews = snap.docs.filter((doc) => doc.data().status === "published").slice(0, 12).map((doc) => {
    const item = doc.data();
    return { id: doc.id, customerName: item.customerName, rating: item.rating, comment: item.comment, createdAt: serializeCallable(item.createdAt) };
  });
  return { reviews };
});

exports.submitCustomerReview = onCall(async (request) => {
  await enforceRateLimit(request, "review-submit", 5, 15 * 60 * 1000);
  const code = cleanText(request.data?.trackingCode, 40).toUpperCase();
  const phone = normalizePhone(request.data?.phone);
  const rating = Number(request.data?.rating);
  const comment = cleanText(request.data?.comment, 800);
  if (!/^AND-(?:[A-F0-9]{8}|[A-F0-9]{32})$/.test(code) || !/^\+?[0-9]{8,15}$/.test(phone) || !Number.isInteger(rating) || rating < 1 || rating > 5) fail("invalid-argument", "Informations d’avis invalides.");
  const found = await db.collection("bookings").where("trackingCode", "==", code).limit(1).get();
  if (found.empty || found.docs[0].data().phoneLookup !== phone) fail("not-found", "Réservation introuvable.");
  const bookingDoc = found.docs[0];
  const booking = bookingDoc.data();
  if (booking.status !== "completed") fail("failed-precondition", "Vous pourrez noter votre expérience après la fin de la location.");
  const ref = db.collection("reviews").doc(bookingDoc.id);
  if ((await ref.get()).exists) fail("already-exists", "Un avis a déjà été envoyé pour cette réservation.");
  await ref.create({ bookingId: bookingDoc.id, trackingCode: code, customerName: cleanText(booking.customerName, 100), modelName: cleanText(booking.modelName, 100), rating, comment, status: "pending", createdAt: Timestamp.now() });
  return { success: true, status: "pending" };
});

exports.listAdminReviews = onCall(async (request) => {
  await requireAdmin(request);
  const snap = await db.collection("reviews").orderBy("createdAt", "desc").limit(150).get();
  return { reviews: snap.docs.map((doc) => serializeCallable({ id: doc.id, ...doc.data() })) };
});

exports.moderateCustomerReview = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const reviewId = cleanText(request.data?.reviewId, 128);
  const status = cleanText(request.data?.status, 24);
  if (!reviewId || !["published", "rejected"].includes(status)) fail("invalid-argument", "Action d’avis invalide.");
  const ref = db.collection("reviews").doc(reviewId);
  if (!(await ref.get()).exists) fail("not-found", "Avis introuvable.");
  await ref.update({ status, moderatedBy: admin.uid, moderatedAt: Timestamp.now() });
  return { success: true, status };
});

exports.saveBookingSignature = onCall(async (request) => {
  await enforceRateLimit(request, "booking-signature", 5, 15 * 60 * 1000);
  const code = cleanText(request.data?.trackingCode, 40).toUpperCase();
  const phone = normalizePhone(request.data?.phone);
  const signature = cleanText(request.data?.signatureBase64, 650000);
  if (!/^AND-(?:[A-F0-9]{8}|[A-F0-9]{32})$/.test(code) || !/^\+?[0-9]{8,15}$/.test(phone) || !/^data:image\/png;base64,[A-Za-z0-9+/=]+$/.test(signature)) fail("invalid-argument", "Signature numérique invalide.");
  const found = await db.collection("bookings").where("trackingCode", "==", code).limit(1).get();
  if (found.empty || found.docs[0].data().phoneLookup !== phone) fail("not-found", "Réservation introuvable.");
  const doc = found.docs[0];
  const booking = doc.data();
  if (!["confirmed", "active"].includes(booking.status)) fail("failed-precondition", "Le contrat peut être signé après confirmation.");
  if (booking.customerSignatureAt) fail("already-exists", "Le contrat est déjà signé.");
  await doc.ref.update({ customerSignatureBase64: signature, customerSignatureAt: Timestamp.now(), customerSignatureMethod: "drawn-on-screen", updatedAt: Timestamp.now() });
  return { success: true, signedAt: new Date().toISOString() };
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
        ...v, id: doc.id,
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
  if (Object.keys(patch).length <= 2) fail("invalid-argument", "Aucune information à enregistrer.");
  await ref.update(patch);
  const updated = await ref.get();
  return {
    success: true,
    vehicleId,
    vehicle: serializeCallable({ ...updated.data(), id: updated.id }),
  };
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

// Update an archived invoice without changing its permanent invoice number or
// original creation metadata. Totals are always recalculated on the server.
exports.updateAdminInvoice = onCall(async (request) => {
  const admin = await requireAdmin(request);
  const data = request.data || {};
  const invoiceId = cleanText(data.invoiceId, 128);
  if (!invoiceId) fail("invalid-argument", "Facture invalide.");
  const ref = db.collection("invoices").doc(invoiceId);
  const current = await ref.get();
  if (!current.exists) fail("not-found", "Facture introuvable.");

  const clientName = cleanText(data.clientName, 180);
  const clientIce = cleanText(data.clientIce, 40);
  const invoiceDate = parseDate(data.invoiceDate, "facture");
  const paymentMethod = cleanText(data.paymentMethod, 40) || "VIREMENT";
  const notes = cleanText(data.notes, 1000);
  const vatRate = Number(data.vatRate ?? 20);
  if (!clientName || !Number.isFinite(vatRate) || vatRate < 0 || vatRate > 100) {
    fail("invalid-argument", "Client ou taux de TVA invalide.");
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
  await ref.update({
    clientName, clientIce, invoiceDate: invoiceDate.toISOString().slice(0, 10),
    paymentMethod, notes, vatRate, items, subtotalMad, vatMad, totalMad,
    updatedAt: Timestamp.now(), updatedBy: admin.uid,
  });
  const updated = await ref.get();
  return serializeCallable({ id: updated.id, ...updated.data() });
});

exports.deleteAdminInvoice = onCall(async (request) => {
  await requireAdmin(request);
  const invoiceId = cleanText(request.data?.invoiceId, 128);
  if (!invoiceId) fail("invalid-argument", "Facture invalide.");
  const ref = db.collection("invoices").doc(invoiceId);
  const snap = await ref.get();
  if (!snap.exists) fail("not-found", "Facture introuvable.");
  await ref.delete();
  return { success: true, invoiceId };
});
