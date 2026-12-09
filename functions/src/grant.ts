import { createHash } from "node:crypto";
import { type Catalog, type PlaybackKind, resolveUID } from "./catalog";
import { playbackURL } from "./cloudflare";
import { registerDevice } from "./devices";

export type ErrorCode = "invalid-argument" | "not-found" | "unauthenticated" | "permission-denied" | "resource-exhausted";

export class GrantError extends Error {
  constructor(public code: ErrorCode, message: string) { super(message); }
}

export interface VerifiedTransaction {
  productId?: string;
  bundleId?: string;
  originalTransactionId?: string;
  revocationDate?: number;
}

export interface Deps {
  catalog: Catalog;
  bundleId: string;
  /** Verifies Apple's signature on a StoreKit 2 signed transaction (JWS) and returns its payload. */
  verify: (signedTransaction: string) => Promise<VerifiedTransaction>;
  loadDevices: (entitlementId: string) => Promise<string[]>;
  saveDevices: (entitlementId: string, devices: string[]) => Promise<void>;
  sign: (videoUID: string) => string;
}

export interface GrantInput {
  songId: string;
  kind: PlaybackKind;
  signedTransaction: string;
  deviceId: string;
}

/** Same derivation as the app's AnonymousBuyerID: first 4 bytes of SHA-256, as hex. */
export const watermarkFor = (originalTransactionId: string) =>
  createHash("sha256").update(originalTransactionId).digest().subarray(0, 4).toString("hex");

export async function grantPlayback(d: Deps, i: GrantInput) {
  if (i.kind !== "video" && i.kind !== "beat") throw new GrantError("invalid-argument", "kind must be video or beat");
  if (!i.songId || !i.signedTransaction || !i.deviceId) throw new GrantError("invalid-argument", "missing field");

  let resolved;
  try { resolved = resolveUID(d.catalog, i.songId, i.kind); }
  catch { throw new GrantError("not-found", "unknown song"); }

  let tx: VerifiedTransaction;
  try { tx = await d.verify(i.signedTransaction); }
  catch { throw new GrantError("unauthenticated", "transaction could not be verified"); }

  if (tx.bundleId !== d.bundleId || tx.productId !== resolved.productId || tx.revocationDate || !tx.originalTransactionId) {
    throw new GrantError("permission-denied", "this purchase does not unlock this song");
  }

  const entitlementId = `ios_${tx.originalTransactionId}`;
  const { allowed, devices } = registerDevice(await d.loadDevices(entitlementId), i.deviceId);
  if (!allowed) throw new GrantError("resource-exhausted", "too many devices for this purchase");
  await d.saveDevices(entitlementId, devices);

  return {
    url: playbackURL(d.sign(resolved.uid)),
    watermarkID: watermarkFor(tx.originalTransactionId),
  };
}
