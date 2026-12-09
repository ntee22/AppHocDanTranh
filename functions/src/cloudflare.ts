import { createSign } from "node:crypto";

export interface SignOptions {
  keyId: string;
  /** The `pem` field Cloudflare returns when a signing key is created: a base64-encoded PEM. */
  pemBase64: string;
  videoUID: string;
  ttlSeconds: number;
  nowSeconds?: number;
  /** ISO country codes allowed to play; omit for no geo restriction. */
  countries?: string[];
}

const b64u = (v: object | Buffer) =>
  (Buffer.isBuffer(v) ? v : Buffer.from(JSON.stringify(v))).toString("base64url");

/** Self-signed Cloudflare Stream playback token (RS256 JWT). */
export function signStreamToken(o: SignOptions): string {
  const now = o.nowSeconds ?? Math.floor(Date.now() / 1000);
  const payload: Record<string, unknown> = { sub: o.videoUID, kid: o.keyId, nbf: now, exp: now + o.ttlSeconds };
  if (o.countries?.length) {
    payload.accessRules = [
      { type: "ip.geoip.country", country: o.countries, action: "allow" },
      { type: "any", action: "block" },
    ];
  }
  const signingInput = `${b64u({ alg: "RS256", kid: o.keyId })}.${b64u(payload)}`;
  const signature = createSign("RSA-SHA256")
    .update(signingInput)
    .sign(Buffer.from(o.pemBase64, "base64").toString("utf8"));
  return `${signingInput}.${b64u(signature)}`;
}

export const playbackURL = (token: string) => `https://videodelivery.net/${token}/manifest/video.m3u8`;
