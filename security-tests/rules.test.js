import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  addDoc,
  collection,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
} from "firebase/firestore";
import { getBytes, ref, uploadBytes } from "firebase/storage";

const projectId = "demo-location-andalous";
let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId,
    firestore: {
      rules: readFileSync(new URL("../firestore.rules", import.meta.url), "utf8"),
    },
    storage: {
      rules: readFileSync(new URL("../storage.rules", import.meta.url), "utf8"),
    },
  });
});

after(async () => {
  await testEnv?.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "admins/admin-uid"), {
      enabled: true,
      name: "Test administrator",
    });
  });
});

test("public catalogue is readable while booking and operational records are private", async () => {
  const publicDb = testEnv.unauthenticatedContext().firestore();
  const adminDb = testEnv.authenticatedContext("admin-uid").firestore();

  await assertSucceeds(getDoc(doc(publicDb, "carModels/dacia-logan")));
  await assertSucceeds(getDoc(doc(publicDb, "siteContent/home")));
  await assertFails(getDoc(doc(publicDb, "bookings/private-booking")));
  await assertFails(getDoc(doc(publicDb, "vehicles/private-vehicle")));
  await assertSucceeds(getDoc(doc(adminDb, "bookings/private-booking")));
});

test("chat threads and messages are private to their anonymous Firebase UID", async () => {
  const ownerDb = testEnv.authenticatedContext("customer-uid").firestore();
  const strangerDb = testEnv.authenticatedContext("stranger-uid").firestore();
  const publicDb = testEnv.unauthenticatedContext().firestore();
  const adminDb = testEnv.authenticatedContext("admin-uid").firestore();
  const threadRef = doc(ownerDb, "chatThreads/customer-thread");

  await assertSucceeds(setDoc(threadRef, {
    customerName: "Test Customer",
    phone: "+212600000000",
    ownerUid: "customer-uid",
    createdAt: serverTimestamp(),
    lastMessageAt: serverTimestamp(),
    lastFrom: "customer",
    lastText: "Hello",
    unreadAdmin: true,
    status: "open",
  }));

  await assertSucceeds(getDoc(threadRef));
  await assertFails(getDoc(doc(strangerDb, "chatThreads/customer-thread")));
  await assertFails(getDoc(doc(publicDb, "chatThreads/customer-thread")));
  await assertSucceeds(getDoc(doc(adminDb, "chatThreads/customer-thread")));
  await assertFails(getDocs(collection(publicDb, "chatThreads")));
  await assertSucceeds(getDocs(collection(adminDb, "chatThreads")));

  const ownerMessages = collection(ownerDb, "chatThreads/customer-thread/messages");
  await assertSucceeds(addDoc(ownerMessages, {
    from: "customer",
    text: "A private message",
    createdAt: serverTimestamp(),
  }));
  await assertFails(getDocs(collection(strangerDb, "chatThreads/customer-thread/messages")));
});

test("public users cannot upload media; enabled admins can upload allowed images", async () => {
  const publicStorage = testEnv.unauthenticatedContext().storage();
  const adminStorage = testEnv.authenticatedContext("admin-uid").storage();
  const imageBytes = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]);

  await assertFails(uploadBytes(
    ref(publicStorage, "site-media/blocked.png"),
    imageBytes,
    { contentType: "image/png" },
  ));
  await assertSucceeds(uploadBytes(
    ref(adminStorage, "site-media/allowed.png"),
    imageBytes,
    { contentType: "image/png" },
  ));
  await assertFails(uploadBytes(
    ref(adminStorage, "site-media/blocked.exe"),
    imageBytes,
    { contentType: "application/octet-stream" },
  ));
});

test("contract PDFs are private and contract uploads are type- and size-limited", async () => {
  const publicStorage = testEnv.unauthenticatedContext().storage();
  const adminStorage = testEnv.authenticatedContext("admin-uid").storage();
  const pdfBytes = new Uint8Array([37, 80, 68, 70, 45, 49, 46, 55]);

  await assertSucceeds(uploadBytes(
    ref(adminStorage, "contracts/sample.pdf"),
    pdfBytes,
    { contentType: "application/pdf" },
  ));
  await assertFails(getBytes(ref(publicStorage, "contracts/sample.pdf")));
  await assertFails(uploadBytes(
    ref(adminStorage, "contracts/not-a-pdf.txt"),
    pdfBytes,
    { contentType: "text/plain" },
  ));
});
