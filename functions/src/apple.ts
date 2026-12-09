import { readFileSync } from "node:fs";
import { join } from "node:path";
import { Environment, SignedDataVerifier } from "@apple/app-store-server-library";
import type { VerifiedTransaction } from "./grant";

const roots = [readFileSync(join(__dirname, "..", "certs", "AppleRootCA-G3.cer"))];

/**
 * Verifies a StoreKit 2 signed transaction against Apple's root CA. Real buyers are Production;
 * App Review and TestFlight are Sandbox, so both must be accepted. Production needs the app's
 * numeric Apple ID (App Store Connect → App Information). Xcode's local StoreKit testing is signed
 * by a local certificate and is intentionally NOT accepted here.
 */
export function makeAppleVerifier(bundleId: string, appAppleId?: number) {
  const verifiers: SignedDataVerifier[] = [];
  if (appAppleId) verifiers.push(new SignedDataVerifier(roots, false, Environment.PRODUCTION, bundleId, appAppleId));
  verifiers.push(new SignedDataVerifier(roots, false, Environment.SANDBOX, bundleId));

  return async (signedTransaction: string): Promise<VerifiedTransaction> => {
    let last: unknown;
    for (const v of verifiers) {
      try { return await v.verifyAndDecodeTransaction(signedTransaction); }
      catch (e) { last = e; }
    }
    throw last ?? new Error("no verifier configured");
  };
}
