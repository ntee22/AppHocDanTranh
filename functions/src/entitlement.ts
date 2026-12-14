import { createHash } from "node:crypto";
import { registerDevice, type DeviceList } from "./devices";

export type ErrorCode = "invalid-argument" | "not-found" | "unauthenticated" | "permission-denied" | "resource-exhausted" | "unavailable";

export class GrantError extends Error {
  constructor(public code: ErrorCode, message: string) { super(message); }
}

export interface VerifiedTransaction {
  productId?: string;
  bundleId?: string;
  originalTransactionId?: string;
  revocationDate?: number;
}

export interface EntitlementDeps {
  bundleId: string;
  /** Which store sold it; also keeps the two stores' device lists apart. Defaults to iOS. */
  platform?: "ios" | "android";
  /** Checks the store's proof of purchase: a StoreKit 2 JWS on iOS, a purchase token on Android. */
  verify: (signedTransaction: string, productId: string) => Promise<VerifiedTransaction>;
  loadDevices: (entitlementId: string) => Promise<DeviceList>;
  saveDevices: (entitlementId: string, list: DeviceList) => Promise<void>;
  /** Milliseconds since 1970; tests pin it. */
  now?: () => number;
}

/** Same derivation as the app's AnonymousBuyerID: first 4 bytes of SHA-256, as hex. */
export const watermarkFor = (originalTransactionId: string) =>
  createHash("sha256").update(originalTransactionId).digest().subarray(0, 4).toString("hex");

/** Throws unless this purchase is genuine, unlocks `productId`, and the device is within its limit. */
export async function checkEntitlement(
  d: EntitlementDeps,
  i: { productId: string; signedTransaction: string; deviceId: string },
) {
  let tx: VerifiedTransaction;
  try { tx = await d.verify(i.signedTransaction, i.productId); }
  catch (e) {
    if (e instanceof GrantError) throw e;
    throw new GrantError("unauthenticated", "transaction could not be verified");
  }

  if (tx.bundleId !== d.bundleId || tx.productId !== i.productId || tx.revocationDate || !tx.originalTransactionId) {
    throw new GrantError("permission-denied", "this purchase does not unlock this item");
  }

  const entitlementId = `${d.platform ?? "ios"}_${tx.originalTransactionId}`;
  const { allowed, list } = registerDevice(await d.loadDevices(entitlementId), i.deviceId, (d.now ?? Date.now)());
  if (!allowed) throw new GrantError("resource-exhausted", "too many devices for this purchase");
  await d.saveDevices(entitlementId, list);

  return { watermarkID: watermarkFor(tx.originalTransactionId) };
}
