import { onCall, HttpsError } from "firebase-functions/v2/https";
import { defineSecret, defineString } from "firebase-functions/params";
import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { makeAppleVerifier } from "./apple";
import { parseCatalog } from "./catalog";
import { signStreamToken } from "./cloudflare";
import { makePlayVerifier } from "./play";
import { GrantError, grantPlayback } from "./grant";

initializeApp();

// Secrets: firebase functions:secrets:set <NAME>
const CF_STREAM_KEY_ID = defineSecret("CF_STREAM_KEY_ID");
const CF_STREAM_PEM = defineSecret("CF_STREAM_PEM"); // the base64 "pem" field from Cloudflare
const PREMIUM_CATALOG = defineSecret("PREMIUM_CATALOG"); // {"su_thanh_hoa":{"productId":"...","videoUID":"...","beatUID":"..."}}
// Plain config (functions/.env): numeric Apple ID of the app, needed to verify Production purchases.
const APPLE_APP_ID = defineString("APPLE_APP_ID", { default: "" });
const IOS_BUNDLE_ID = defineString("IOS_BUNDLE_ID", { default: "hocdantranh.vn.HocDanTranh-Guzheng-DanThanh" });

const ANDROID_PACKAGE = defineString("ANDROID_PACKAGE", { default: "vn.hocdantranh.guzheng" });

const TOKEN_TTL_SECONDS = 2 * 60 * 60;

export const getPlaybackToken = onCall(
  { region: "asia-southeast1", secrets: [CF_STREAM_KEY_ID, CF_STREAM_PEM, PREMIUM_CATALOG], maxInstances: 10 },
  async (request) => {
    const data = (request.data ?? {}) as Record<string, unknown>;
    const db = getFirestore();
    const entitlement = (id: string) => db.collection("entitlements").doc(id);

    // Builds before Android existed send no platform; they are all iOS.
    const platform = data.platform === "android" ? "android" : "ios";

    try {
      return await grantPlayback(
        {
          catalog: parseCatalog(PREMIUM_CATALOG.value()),
          platform,
          bundleId: platform === "android" ? ANDROID_PACKAGE.value() : IOS_BUNDLE_ID.value(),
          verify: platform === "android"
            ? makePlayVerifier(ANDROID_PACKAGE.value())
            : makeAppleVerifier(IOS_BUNDLE_ID.value(), Number(APPLE_APP_ID.value()) || undefined),
          loadDevices: async (id) => ((await entitlement(id).get()).get("devices") as string[] | undefined) ?? [],
          saveDevices: async (id, devices) => {
            await entitlement(id).set({ platform, devices, updatedAt: FieldValue.serverTimestamp() }, { merge: true });
          },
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
      );
    } catch (e) {
      if (e instanceof GrantError) throw new HttpsError(e.code, e.message);
      throw e;
    }
  },
);
