import { describe, it, expect } from "vitest";
import type { DeviceList } from "../src/devices";
import { grantPlayback, type Deps } from "../src/grant";
import { parseCatalog } from "../src/catalog";

const catalog = parseCatalog(JSON.stringify({ su_thanh_hoa: { productId: "prod1", videoUID: "VID", beatUID: "BEAT" } }));

function deps(over: Partial<Deps> = {}): Deps & { saved: Record<string, DeviceList> } {
  const saved: Record<string, DeviceList> = {};
  return {
    catalog,
    bundleId: "app.bundle",
    verify: async () => ({ productId: "prod1", bundleId: "app.bundle", originalTransactionId: "999" }),
    loadDevices: async (id) => saved[id] ?? { devices: [], seen: {} },
    now: () => 1000,
    saveDevices: async (id, d) => { saved[id] = d; },
    sign: (uid) => `token-for-${uid}`,
    saved,
    ...over,
  };
}
const input = { songId: "su_thanh_hoa", kind: "video" as const, signedTransaction: "jws", deviceId: "dev1" };

describe("grantPlayback", () => {
  it("returns a video URL and an anonymous watermark, and records the device", async () => {
    const d = deps();
    const r = await grantPlayback(d, input);
    expect(r.url).toBe("https://videodelivery.net/token-for-VID/manifest/video.m3u8");
    expect(r.watermarkID).toMatch(/^[0-9a-f]{8}$/);
    expect(d.saved["ios_999"]).toMatchObject({ devices: ["dev1"] });
  });

  it("uses the beat UID for kind beat", async () => {
    const r = await grantPlayback(deps(), { ...input, kind: "beat" });
    expect(r.url).toContain("token-for-BEAT");
  });

  it("rejects a transaction for another product, another bundle, or a refund", async () => {
    await expect(grantPlayback(deps({ verify: async () => ({ productId: "other", bundleId: "app.bundle", originalTransactionId: "1" }) }), input)).rejects.toMatchObject({ code: "permission-denied" });
    await expect(grantPlayback(deps({ verify: async () => ({ productId: "prod1", bundleId: "evil", originalTransactionId: "1" }) }), input)).rejects.toMatchObject({ code: "permission-denied" });
    await expect(grantPlayback(deps({ verify: async () => ({ productId: "prod1", bundleId: "app.bundle", originalTransactionId: "1", revocationDate: 5 }) }), input)).rejects.toMatchObject({ code: "permission-denied" });
  });

  it("rejects a transaction that fails verification", async () => {
    await expect(grantPlayback(deps({ verify: async () => { throw new Error("bad signature"); } }), input)).rejects.toMatchObject({ code: "unauthenticated" });
  });

  it("refuses the fourth device of one purchase", async () => {
    const d = deps();
    d.saved["ios_999"] = { devices: ["a", "b", "c"], seen: {}, swappedAt: 1000 };
    await expect(grantPlayback(d, input)).rejects.toMatchObject({ code: "resource-exhausted" });
  });

  it("lets a new phone take the place of the one unused longest", async () => {
    const d = deps();
    d.saved["ios_999"] = { devices: ["a", "b", "c"], seen: { a: 900, b: 100, c: 800 } };
    await grantPlayback(d, input);
    expect(d.saved["ios_999"]).toMatchObject({ devices: ["a", "c", "dev1"], swappedAt: 1000 });
  });

  it("rejects an unknown song and malformed input", async () => {
    await expect(grantPlayback(deps(), { ...input, songId: "nope" })).rejects.toMatchObject({ code: "not-found" });
    await expect(grantPlayback(deps(), { ...input, kind: "x" as never })).rejects.toMatchObject({ code: "invalid-argument" });
    await expect(grantPlayback(deps(), { ...input, signedTransaction: "" })).rejects.toMatchObject({ code: "invalid-argument" });
  });

  it("keeps Android purchases apart and asks the verifier about the song's product", async () => {
    const asked: string[] = [];
    const d = deps({ platform: "android", verify: async (_, productId) => { asked.push(productId); return { productId, bundleId: "app.bundle", originalTransactionId: "GPA.1" }; } });
    await grantPlayback(d, input);
    expect(asked).toEqual(["prod1"]);
    expect(d.saved["android_GPA.1"]).toMatchObject({ devices: ["dev1"] });
  });
});
