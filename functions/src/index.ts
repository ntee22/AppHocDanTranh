import { onCall, HttpsError } from "firebase-functions/v2/https";
import { defineSecret, defineString } from "firebase-functions/params";
import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { makeAppleVerifier } from "./apple";
import { parseCatalog } from "./catalog";
import { signStreamToken } from "./cloudflare";
import { makePlayVerifier } from "./play";
import { grantBook, PAGE_URL_TTL_SECONDS } from "./books";
import { GrantError, type EntitlementDeps } from "./entitlement";
import { grantPlayback } from "./grant";
import { makeR2Signer } from "./r2";

initializeApp();

// Secrets: firebase functions:secrets:set <NAME>
const CF_STREAM_KEY_ID = defineSecret("CF_STREAM_KEY_ID");
const CF_STREAM_PEM = defineSecret("CF_STREAM_PEM"); // the base64 "pem" field from Cloudflare
const PREMIUM_CATALOG = defineSecret("PREMIUM_CATALOG"); // {"su_thanh_hoa":{"productId":"...","videoUID":"...","beatUID":"..."}}
const R2_ACCOUNT_ID = defineSecret("R2_ACCOUNT_ID");
const R2_ACCESS_KEY_ID = defineSecret("R2_ACCESS_KEY_ID"); // read-only key, guzheng-books bucket only
const R2_SECRET_ACCESS_KEY = defineSecret("R2_SECRET_ACCESS_KEY");
// Plain config (functions/.env): numeric Apple ID of the app, needed to verify Production purchases.
const APPLE_APP_ID = defineString("APPLE_APP_ID", { default: "" });
const IOS_BUNDLE_ID = defineString("IOS_BUNDLE_ID", { default: "hocdantranh.vn.HocDanTranh-Guzheng-DanThanh" });

const ANDROID_PACKAGE = defineString("ANDROID_PACKAGE", { default: "vn.hocdantranh.guzheng" });

const BOOK_BUCKET = "guzheng-books";
const TOKEN_TTL_SECONDS = 2 * 60 * 60;

/** How purchases are verified and devices counted: the same for every paid item. */
function entitlementDeps(data: Record<string, unknown>): EntitlementDeps {
  const db = getFirestore();
  const entitlement = (id: string) => db.collection("entitlements").doc(id);
  // Builds before Android existed send no platform; they are all iOS.
  const platform = data.platform === "android" ? "android" : "ios";
  return {
    platform,
    bundleId: platform === "android" ? ANDROID_PACKAGE.value() : IOS_BUNDLE_ID.value(),
    verify: platform === "android"
      ? makePlayVerifier(ANDROID_PACKAGE.value())
      : makeAppleVerifier(IOS_BUNDLE_ID.value(), Number(APPLE_APP_ID.value()) || undefined),
    loadDevices: async (id) => {
      const doc = await entitlement(id).get();
      return {
        devices: (doc.get("devices") as string[] | undefined) ?? [],
        seen: (doc.get("seen") as Record<string, number> | undefined) ?? {},
        swappedAt: doc.get("swappedAt") as number | undefined,
      };
    },
    saveDevices: async (id, { devices, seen, swappedAt }) => {
      // set without merge: a replaced device's date must go, not linger in the map.
      await entitlement(id).set({
        platform, devices, seen, ...(swappedAt === undefined ? {} : { swappedAt }),
        updatedAt: FieldValue.serverTimestamp(),
      });
    },
  };
}

async function asHttps<T>(work: () => Promise<T>): Promise<T> {
  try {
    return await work();
  } catch (e) {
    if (e instanceof GrantError) throw new HttpsError(e.code, e.message);
    throw e;
  }
}

export const getPlaybackToken = onCall(
  { region: "asia-southeast1", secrets: [CF_STREAM_KEY_ID, CF_STREAM_PEM, PREMIUM_CATALOG], maxInstances: 10 },
  async (request) => {
    const data = (request.data ?? {}) as Record<string, unknown>;
    return asHttps(() => grantPlayback(
      {
        ...entitlementDeps(data),
        catalog: parseCatalog(PREMIUM_CATALOG.value()),
        sign: (videoUID) =>
          signStreamToken({
            keyId: CF_STREAM_KEY_ID.value(),
            pemBase64: CF_STREAM_PEM.value(),
            videoUID,
            ttlSeconds: TOKEN_TTL_SECONDS,
          }),
      },
      {
        songId: String(data.songId ?? ""),
        kind: data.kind as "video" | "beat",
        signedTransaction: String(data.signedTransaction ?? ""),
        deviceId: String(data.deviceId ?? ""),
      },
    ));
  },
);

/** Short-lived links to every page of a purchased book. */
export const getBookAccess = onCall(
  { region: "asia-southeast1", secrets: [R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY], maxInstances: 10 },
  async (request) => {
    const data = (request.data ?? {}) as Record<string, unknown>;
    return asHttps(() => grantBook(
      {
        ...entitlementDeps(data),
        signKey: makeR2Signer({
          accountId: R2_ACCOUNT_ID.value(),
          accessKeyId: R2_ACCESS_KEY_ID.value(),
          secretAccessKey: R2_SECRET_ACCESS_KEY.value(),
          bucket: BOOK_BUCKET,
          ttlSeconds: PAGE_URL_TTL_SECONDS,
        }),
      },
      {
        bookId: String(data.bookId ?? ""),
        signedTransaction: String(data.signedTransaction ?? ""),
        deviceId: String(data.deviceId ?? ""),
      },
    ));
  },
);
