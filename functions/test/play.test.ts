import { describe, it, expect } from "vitest";
import { makePlayVerifier } from "../src/play";

const ok = { purchaseState: 0, orderId: "GPA.1", acknowledgementState: 1 };
const verifier = (reply: () => Promise<unknown>, urls: string[] = []) =>
  makePlayVerifier("vn.app", async (url) => { urls.push(url); return reply() as never; });

describe("makePlayVerifier", () => {
  it("looks the token up under the app and product, and returns the order as the purchase id", async () => {
    const urls: string[] = [];
    const tx = await verifier(async () => ok, urls)("tok/1", "prod1");
    expect(urls[0]).toBe("https://androidpublisher.googleapis.com/androidpublisher/v3/applications/vn.app/purchases/products/prod1/tokens/tok%2F1");
    expect(tx).toEqual({ productId: "prod1", bundleId: "vn.app", originalTransactionId: "GPA.1", revocationDate: undefined });
  });

  it("marks cancelled or pending purchases as not owned", async () => {
    for (const purchaseState of [1, 2]) {
      const tx = await verifier(async () => ({ ...ok, purchaseState }))("t", "prod1");
      expect(tx.revocationDate).toBeDefined();
    }
  });

  it("separates a bad token from Play being unreachable or unauthorised", async () => {
    const fail = (status: number) => async () => { throw { response: { status } }; };
    await expect(verifier(fail(404))("t", "p")).rejects.not.toMatchObject({ code: "unavailable" });
    await expect(verifier(fail(403))("t", "p")).rejects.toMatchObject({ code: "unavailable" });
    await expect(verifier(fail(500))("t", "p")).rejects.toMatchObject({ code: "unavailable" });
  });
});
