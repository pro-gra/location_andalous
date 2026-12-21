import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import { collection, doc, getDoc, getDocs, setDoc } from "firebase/firestore";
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
  await testEnv.clearStorage();
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "admins/admin-uid"), {
      enabled: true,
      name: "Test administrator",
    });
  });
});

test("public catalogue reads are allowed; customer booking records stay private", async () => {
  const publicDb = testEnv.unauthenticatedContext().firestore();
  const adminDb = testEnv.authenticatedContext("admin-uid").firestore();

  await assertSucceeds(getDoc(doc(publicDb, "carModels/dacia-logan")));
  await assertFails(getDoc(doc(publicDb, "bookings/private-booking")));
  await assertSucceeds(getDoc(doc(adminDb, "bookings/private-booking")));
});

test("chat conversation IDs remain bearer capabilities; listing is admin-only", async () => {
  const publicDb = testEnv.unauthenticatedContext().firestore();
  const adminDb = testEnv.authenticatedContext("admin-uid").firestore();

  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "chatThreads/thread-identifier-123456"), {
      customerName: "Test Customer",
      phone: "+212600000000",
      lastText: "Hello",
      status: "open",
    });
  });

  await assertSucceeds(getDoc(doc(publicDb, "chatThreads/thread-identifier-123456")));
  await assertFails(getDocs(collection(publicDb, "chatThreads")));
  await assertSucceeds(getDocs(collection(adminDb, "chatThreads")));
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
    { contentType: "image/png" },
  ));
});

test("contracts remain private and uploads are restricted to PDF", async () => {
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
