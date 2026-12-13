import { checkEntitlement, GrantError, type EntitlementDeps } from "./entitlement";

export interface Book {
  productId: string;
  /** Bump after uploading corrected pages to `<prefix>/v<version>/`; apps then re-download. */
  version: number;
  pageCount: number;
  prefix: string;
}

export const BOOKS: Record<string, Book> = {
  co_tranh: { productId: "book_cotranh", version: 1, pageCount: 113, prefix: "co-tranh" },
};

export const PAGE_URL_TTL_SECONDS = 3600;

export const pageKey = (b: Book, page: number) => `${b.prefix}/v${b.version}/${String(page).padStart(3, "0")}.jpg`;
export const tocKey = (b: Book) => `${b.prefix}/v${b.version}/toc.json`;

export interface BookDeps extends EntitlementDeps {
  signKey: (key: string) => Promise<string>;
}

export interface BookAccess {
  version: number;
  pageCount: number;
  pageURLs: string[];
  tocURL: string;
  watermarkID: string;
  expiresInSeconds: number;
}

export async function grantBook(
  d: BookDeps,
  i: { bookId: string; signedTransaction: string; deviceId: string },
): Promise<BookAccess> {
  if (!i.bookId || !i.signedTransaction || !i.deviceId) throw new GrantError("invalid-argument", "missing field");
  if (!Object.hasOwn(BOOKS, i.bookId)) throw new GrantError("not-found", "unknown book");
  const book = BOOKS[i.bookId];

  const { watermarkID } = await checkEntitlement(d, { ...i, productId: book.productId });

  const pages = Array.from({ length: book.pageCount }, (_, n) => pageKey(book, n + 1));
  const [tocURL, ...pageURLs] = await Promise.all([tocKey(book), ...pages].map(d.signKey));
  return { version: book.version, pageCount: book.pageCount, pageURLs, tocURL, watermarkID, expiresInSeconds: PAGE_URL_TTL_SECONDS };
}
