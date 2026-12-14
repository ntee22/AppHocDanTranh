import { describe, it, expect } from "vitest";
import { makeR2Signer } from "../src/r2";

const ACCOUNT = "0123456789abcdef0123456789abcdef";
const KEY_ID = "0123456789abcdef0123456789abcdef";
const SECRET = "f".repeat(64);
const options = { accessKeyId: KEY_ID, secretAccessKey: SECRET, bucket: "guzheng-books", ttlSeconds: 3600 };

describe("makeR2Signer", () => {
  it("presigns a time-limited GET for one private object", async () => {
    const sign = makeR2Signer({ ...options, accountId: ACCOUNT });
    const raw = await sign("co-tranh/v1/001.jpg");
    const url = new URL(raw);
    expect(url.protocol).toBe("https:");
    expect(url.host).toBe(`${ACCOUNT}.r2.cloudflarestorage.com`);
    expect(url.pathname).toBe("/guzheng-books/co-tranh/v1/001.jpg");
    expect(url.searchParams.get("X-Amz-Expires")).toBe("3600");
    expect(url.searchParams.get("X-Amz-Credential")).toMatch(/^0123456789abcdef0123456789abcdef\/\d{8}\/auto\/s3\/aws4_request$/);
    expect(url.searchParams.get("X-Amz-Signature")).toMatch(/^[0-9a-f]{64}$/);
    expect(raw).not.toContain(SECRET);
  });

  it("ignores spaces and a line break pasted around the account ID", async () => {
    const url = new URL(await makeR2Signer({ ...options, accountId: ` ${ACCOUNT}\n` })("co-tranh/v1/001.jpg"));
    expect(url.host).toBe(`${ACCOUNT}.r2.cloudflarestorage.com`);
  });

  it("refuses an account ID that is not one Cloudflare ID, instead of signing links to no host", () => {
    expect(() => makeR2Signer({ ...options, accountId: ACCOUNT.repeat(3) })).toThrow(/R2 account ID/);
    expect(() => makeR2Signer({ ...options, accountId: "" })).toThrow(/R2 account ID/);
  });

  it("refuses R2 keys of the wrong length, such as a key pasted twice", () => {
    expect(() => makeR2Signer({ ...options, accountId: ACCOUNT, accessKeyId: KEY_ID.repeat(2) })).toThrow(/R2 access key ID/);
    expect(() => makeR2Signer({ ...options, accountId: ACCOUNT, secretAccessKey: SECRET.repeat(2) })).toThrow(/R2 secret/);
  });
});
