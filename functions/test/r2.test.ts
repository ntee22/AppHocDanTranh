import { describe, it, expect } from "vitest";
import { makeR2Signer } from "../src/r2";

describe("makeR2Signer", () => {
  it("presigns a time-limited GET for one private object", async () => {
    const sign = makeR2Signer({ accountId: "acc", accessKeyId: "AKID", secretAccessKey: "topsecret", bucket: "guzheng-books", ttlSeconds: 3600 });
    const raw = await sign("co-tranh/v1/001.jpg");
    const url = new URL(raw);
    expect(url.protocol).toBe("https:");
    expect(url.host).toBe("acc.r2.cloudflarestorage.com");
    expect(url.pathname).toBe("/guzheng-books/co-tranh/v1/001.jpg");
    expect(url.searchParams.get("X-Amz-Expires")).toBe("3600");
    expect(url.searchParams.get("X-Amz-Credential")).toMatch(/^AKID\/\d{8}\/auto\/s3\/aws4_request$/);
    expect(url.searchParams.get("X-Amz-Signature")).toMatch(/^[0-9a-f]{64}$/);
    expect(raw).not.toContain("topsecret");
  });
});
