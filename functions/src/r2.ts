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
  const client = new AwsClient({
    accessKeyId: o.accessKeyId, secretAccessKey: o.secretAccessKey, service: "s3", region: "auto",
  });
  return async (key: string): Promise<string> => {
    const url = new URL(`https://${o.accountId}.r2.cloudflarestorage.com/${o.bucket}/${key}`);
    url.searchParams.set("X-Amz-Expires", String(o.ttlSeconds));
    return (await client.sign(url, { method: "GET", aws: { signQuery: true } })).url;
  };
}
