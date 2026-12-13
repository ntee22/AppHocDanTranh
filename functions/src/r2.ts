import { AwsClient } from "aws4fetch";

export interface R2Options {
  accountId: string;
  accessKeyId: string;
  secretAccessKey: string;
  bucket: string;
  ttlSeconds: number;
}

/** Returns a function that presigns a GET for one object of a private R2 bucket. */
export function makeR2Signer(o: R2Options) {
  // A pasted secret can carry a line break or be pasted twice; either way every link would
  // point at a host that does not exist, and apps would only see "no connection".
  const accountId = o.accountId.trim();
  if (!/^[0-9a-f]{32}$/.test(accountId)) {
    throw new Error(`R2 account ID must be 32 hex characters, got ${accountId.length}`);
  }
  const accessKeyId = o.accessKeyId.trim();
  const secretAccessKey = o.secretAccessKey.trim();
  // Cloudflare R2 API tokens: a 32-character key ID and a 64-character secret.
  if (!/^[0-9a-f]{32}$/.test(accessKeyId)) {
    throw new Error(`R2 access key ID must be 32 hex characters, got ${accessKeyId.length}`);
  }
  if (!/^[0-9a-f]{64}$/.test(secretAccessKey)) {
    throw new Error(`R2 secret access key must be 64 hex characters, got ${secretAccessKey.length}`);
  }
  const client = new AwsClient({
    accessKeyId, secretAccessKey, service: "s3", region: "auto",
  });
  return async (key: string): Promise<string> => {
    const url = new URL(`https://${accountId}.r2.cloudflarestorage.com/${o.bucket}/${key}`);
    url.searchParams.set("X-Amz-Expires", String(o.ttlSeconds));
    return (await client.sign(url, { method: "GET", aws: { signQuery: true } })).url;
  };
}
