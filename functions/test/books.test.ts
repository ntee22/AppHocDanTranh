import { describe, it, expect } from "vitest";
import type { DeviceList } from "../src/devices";
import { grantBook, type BookDeps } from "../src/books";

function deps(over: Partial<BookDeps> = {}) {
  const saved: Record<string, DeviceList> = {};
  const signed: string[] = [];
  const d: BookDeps = {
    bundleId: "app.bundle",
    verify: async () => ({ productId: "book_cotranh", bundleId: "app.bundle", originalTransactionId: "777" }),
    loadDevices: async (id) => saved[id] ?? { devices: [], seen: {} },
    now: () => 1000,
    saveDevices: async (id, v) => { saved[id] = v; },
    signKey: async (key) => { signed.push(key); return "signed:" + key; },
    ...over,
  };
  return { d, saved, signed };
}
const input = { bookId: "co_tranh", signedTransaction: "jws", deviceId: "dev1" };

describe("grantBook", () => {
  it("signs every page of the purchased book, in order", async () => {
    const { d, saved } = deps();
    const r = await grantBook(d, input);
    expect(r).toMatchObject({ version: 1, pageCount: 113, expiresInSeconds: 3600 });
    expect(r.pageURLs).toHaveLength(113);
    expect(r.pageURLs[0]).toBe("signed:co-tranh/v1/001.jpg");
    expect(r.pageURLs[112]).toBe("signed:co-tranh/v1/113.jpg");
    expect(r.tocURL).toBe("signed:co-tranh/v1/toc.json");
    expect(r.watermarkID).toMatch(/^[0-9a-f]{8}$/);
    expect(saved["ios_777"]).toMatchObject({ devices: ["dev1"] });
  });

  const tx = { productId: "book_cotranh", bundleId: "app.bundle", originalTransactionId: "777" };
  const refused: [string, Partial<BookDeps>, Partial<typeof input>, string][] = [
    ["a purchase of the song", { verify: async () => ({ ...tx, productId: "song_suthanhhoa_combo" }) }, {}, "permission-denied"],
    ["a refunded purchase", { verify: async () => ({ ...tx, revocationDate: 5 }) }, {}, "permission-denied"],
    ["a purchase from another app", { verify: async () => ({ ...tx, bundleId: "evil" }) }, {}, "permission-denied"],
    ["a bad signature", { verify: async () => { throw new Error("bad"); } }, {}, "unauthenticated"],
    ["a fourth device right after a swap", { loadDevices: async () => ({ devices: ["a", "b", "c"], seen: {}, swappedAt: 1000 }) }, {}, "resource-exhausted"],
    ["an unknown book", {}, { bookId: "nope" }, "not-found"],
    ["a book id from Object.prototype", {}, { bookId: "constructor" }, "not-found"],
    ["a missing transaction", {}, { signedTransaction: "" }, "invalid-argument"],
    ["a missing device", {}, { deviceId: "" }, "invalid-argument"],
  ];
  it.each(refused)("refuses %s and signs nothing", async (_, over, inp, code) => {
    const { d, signed } = deps(over);
    await expect(grantBook(d, { ...input, ...inp })).rejects.toMatchObject({ code });
    expect(signed).toEqual([]);
  });
});
