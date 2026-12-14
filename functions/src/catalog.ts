export type PlaybackKind = "video" | "beat";

export interface CatalogEntry {
  productId: string;
  videoUID: string;
  beatUID: string;
}
export type Catalog = Record<string, CatalogEntry>;

/** Catalog lives in server config (never in the public repo or the app): songId -> product + Stream UIDs. */
export function parseCatalog(json: string): Catalog {
  const data = JSON.parse(json) as Catalog;
  for (const [songId, e] of Object.entries(data)) {
    if (!e || typeof e.productId !== "string" || typeof e.videoUID !== "string" || typeof e.beatUID !== "string") {
      throw new Error(`invalid catalog entry: ${songId}`);
    }
  }
  return data;
}

export function resolveUID(catalog: Catalog, songId: string, kind: PlaybackKind) {
  const entry = catalog[songId];
  if (!entry) throw new Error(`unknown song: ${songId}`);
  return { uid: kind === "video" ? entry.videoUID : entry.beatUID, productId: entry.productId };
}
