import { describe, it, expect } from "vitest";
import { generateKeyPairSync, createVerify } from "node:crypto";
import { signStreamToken } from "../src/cloudflare";
import { parseCatalog, resolveUID } from "../src/catalog";
import { registerDevice } from "../src/devices";

const b64u = (s: string) => JSON.parse(Buffer.from(s, "base64url").toString());

describe("signStreamToken", () => {
  const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
  const pem = privateKey.export({ type: "pkcs8", format: "pem" }).toString();
  const pemBase64 = Buffer.from(pem).toString("base64"); // Cloudflare returns the PEM base64-encoded

  it("signs an RS256 JWT with kid, sub, nbf and exp, verifiable with the public key", () => {
    const token = signStreamToken({ keyId: "kid1", pemBase64, videoUID: "vid1", ttlSeconds: 3600, nowSeconds: 1000 });
    const [h, p, sig] = token.split(".");
    expect(b64u(h)).toEqual({ alg: "RS256", kid: "kid1" });
    expect(b64u(p)).toEqual({ sub: "vid1", kid: "kid1", nbf: 1000, exp: 4600 });
    const ok = createVerify("RSA-SHA256").update(`${h}.${p}`).verify(publicKey, Buffer.from(sig, "base64url"));
    expect(ok).toBe(true);
  });

  it("adds a country accessRule when countries are given", () => {
    const token = signStreamToken({ keyId: "k", pemBase64, videoUID: "v", ttlSeconds: 60, nowSeconds: 0, countries: ["VN"] });
    expect(b64u(token.split(".")[1]).accessRules).toEqual([
      { type: "ip.geoip.country", country: ["VN"], action: "allow" },
      { type: "any", action: "block" },
    ]);
  });
});

describe("catalog", () => {
  const json = JSON.stringify({ su_thanh_hoa: { productId: "p1", videoUID: "V", beatUID: "B" } });

  it("resolves video and beat UIDs and the product", () => {
    const c = parseCatalog(json);
    expect(resolveUID(c, "su_thanh_hoa", "video")).toEqual({ uid: "V", productId: "p1" });
    expect(resolveUID(c, "su_thanh_hoa", "beat")).toEqual({ uid: "B", productId: "p1" });
  });

  it("rejects an unknown song and malformed config", () => {
    expect(() => resolveUID(parseCatalog(json), "nope", "video")).toThrow(/unknown song/);
    expect(() => parseCatalog("{}x")).toThrow();
    expect(() => parseCatalog(JSON.stringify({ a: { productId: "p" } }))).toThrow(/invalid catalog/);
  });
});

describe("registerDevice", () => {
  it("allows a known device and adds new ones up to the limit", () => {
    expect(registerDevice(["a"], "a", 3)).toEqual({ allowed: true, devices: ["a"] });
    expect(registerDevice(["a"], "b", 3)).toEqual({ allowed: true, devices: ["a", "b"] });
  });
  it("refuses a fourth device and leaves the list unchanged", () => {
    expect(registerDevice(["a", "b", "c"], "d", 3)).toEqual({ allowed: false, devices: ["a", "b", "c"] });
  });
  it("refuses an empty device id", () => {
    expect(registerDevice([], "", 3).allowed).toBe(false);
  });
});
