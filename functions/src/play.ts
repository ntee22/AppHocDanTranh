import { GoogleAuth } from "google-auth-library";
import { GrantError, type VerifiedTransaction } from "./grant";

interface ProductPurchase {
  purchaseState?: number; // 0 purchased, 1 cancelled/refunded, 2 pending
  orderId?: string;
}

type Get = (url: string) => Promise<ProductPurchase>;

/** Calls the Play Developer API as the function's own service account (invited in Play Console). */
const authorisedGet: Get = (() => {
  const auth = new GoogleAuth({ scopes: ["https://www.googleapis.com/auth/androidpublisher"] });
  return async (url: string) => (await auth.request<ProductPurchase>({ url })).data;
})();

/**
 * Asks Google whether a purchase token really bought `productId`. Same result shape as the
 * Apple verifier, so one set of rules in grant.ts covers both stores.
 */
export function makePlayVerifier(packageName: string, get: Get = authorisedGet) {
  return async (purchaseToken: string, productId: string): Promise<VerifiedTransaction> => {
    const url = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" +
      `${packageName}/purchases/products/${productId}/tokens/${encodeURIComponent(purchaseToken)}`;
    let purchase: ProductPurchase;
    try {
      purchase = await get(url);
    } catch (e) {
      const status = (e as { response?: { status?: number } }).response?.status;
      if (status === 400 || status === 404 || status === 410) throw e; // not a real token
      console.error("Play Developer API call failed", status, e);
      throw new GrantError("unavailable", "could not reach Google Play");
    }
    return {
      productId,
      bundleId: packageName,
      originalTransactionId: purchase.orderId,
      revocationDate: purchase.purchaseState === 0 ? undefined : Date.now(),
    };
  };
}
