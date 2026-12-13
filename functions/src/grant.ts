import { type Catalog, type PlaybackKind, resolveUID } from "./catalog";
import { playbackURL } from "./cloudflare";
import { checkEntitlement, GrantError, type EntitlementDeps } from "./entitlement";

export { GrantError, watermarkFor, type ErrorCode, type VerifiedTransaction } from "./entitlement";

export interface Deps extends EntitlementDeps {
  catalog: Catalog;
  sign: (videoUID: string) => string;
}

export interface GrantInput {
  songId: string;
  kind: PlaybackKind;
  signedTransaction: string;
  deviceId: string;
}

export async function grantPlayback(d: Deps, i: GrantInput) {
  if (i.kind !== "video" && i.kind !== "beat") throw new GrantError("invalid-argument", "kind must be video or beat");
  if (!i.songId || !i.signedTransaction || !i.deviceId) throw new GrantError("invalid-argument", "missing field");

  let resolved;
  try { resolved = resolveUID(d.catalog, i.songId, i.kind); }
  catch { throw new GrantError("not-found", "unknown song"); }

  const { watermarkID } = await checkEntitlement(d, { ...i, productId: resolved.productId });
  return { url: playbackURL(d.sign(resolved.uid)), watermarkID };
}
