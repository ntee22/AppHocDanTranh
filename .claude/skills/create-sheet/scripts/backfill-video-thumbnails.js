// Backfills the `thumbnail` field on TikTok docs in the `videos` collection.
//
// TikTok's oEmbed no longer returns `thumbnail_url`, and the cover links on its CDN
// are signed and expire within about a day. So: read the cover from the public video
// page, copy the bytes into Firebase Storage (video-thumbnails/<docId>.jpg) with a
// download token, and store that durable URL in Firestore. The app reads `thumbnail`
// first (ThumbnailLoader.swift).
//
//   node backfill-video-thumbnails.js            # dry run: shows what would change
//   node backfill-video-thumbnails.js --commit   # upload + write
//   node backfill-video-thumbnails.js --commit --force   # redo docs that already have one
const crypto = require('crypto');
const { db } = require('./lib');

const COMMIT = process.argv.includes('--commit');
const FORCE = process.argv.includes('--force');
const BUCKET = 'apphocdantranh.firebasestorage.app';
const UA = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/130.0 Safari/537.36';

async function coverURL(videoURL) {
  const res = await fetch(videoURL, { headers: { 'User-Agent': UA } });
  if (!res.ok) throw new Error(`page HTTP ${res.status}`);
  const html = await res.text();
  const m = html.match(/"originCover":"([^"]+)"/) || html.match(/"cover":"([^"]+)"/);
  if (!m) throw new Error('no cover in page (TikTok layout changed?)');
  return JSON.parse(`"${m[1]}"`); // unescape /
}

async function main() {
  const firestore = db();
  const { getStorage } = require('firebase-admin/storage');
  const bucket = getStorage().bucket(BUCKET);

  const snap = await firestore.collection('videos').get();
  let failed = 0;
  for (const doc of snap.docs) {
    const v = doc.data();
    if (v.source !== 'tiktok') continue;
    if (v.thumbnail && !FORCE) { console.log(`skip  ${doc.id} (has thumbnail)`); continue; }
    try {
      const cover = await coverURL(v.url);
      const img = await fetch(cover, { headers: { 'User-Agent': UA } });
      const type = img.headers.get('content-type') || '';
      if (!img.ok || !type.startsWith('image/')) throw new Error(`cover HTTP ${img.status} ${type}`);
      const bytes = Buffer.from(await img.arrayBuffer());
      if (!COMMIT) { console.log(`would ${doc.id} ${(bytes.length / 1024).toFixed(0)} KB  ${v.title}`); continue; }

      const path = `video-thumbnails/${doc.id}.jpg`;
      const token = crypto.randomUUID();
      await bucket.file(path).save(bytes, {
        contentType: type,
        metadata: { cacheControl: 'public, max-age=31536000', metadata: { firebaseStorageDownloadTokens: token } },
      });
      const url = `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/` +
        `${encodeURIComponent(path)}?alt=media&token=${token}`;
      await doc.ref.update({ thumbnail: url });
      console.log(`done  ${doc.id}  ${v.title}`);
    } catch (e) {
      failed++;
      console.log(`FAIL  ${doc.id}  ${v.title}: ${e.message}`);
    }
  }
  if (!COMMIT) console.log('\nDry run. Re-run with --commit to upload and write.');
  process.exitCode = failed ? 1 : 0;
}

main().catch(e => { console.error(e); process.exit(1); });
