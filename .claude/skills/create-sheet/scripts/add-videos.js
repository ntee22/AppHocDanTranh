// Add video links to the top of the Firestore `videos` collection (the Video tab).
//
//   node add-videos.js [input.json]            # dry run — writes nothing
//   node add-videos.js [input.json] --commit   # actually write
//
// Input JSON: array of { url, category, title, order? }
//   category: intro | songs | tips | tutorial
//   url:      a YouTube or TikTok link (`source` is derived from it)
// Listed FIRST ends up TOPMOST, which is also the big featured card in the app.
//
const path = require('path');
const { db } = require('./lib');

const CATEGORIES = ['intro', 'songs', 'tips', 'tutorial'];

const args = process.argv.slice(2);
const COMMIT = args.includes('--commit');
const inputArg = args.find(a => !a.startsWith('--')) || 'new-videos.json';
const inputPath = path.resolve(inputArg);

function sourceOf(urlString) {
  let host;
  try {
    const u = new URL(urlString);
    if (u.protocol !== 'https:') return null;
    host = u.hostname.replace(/^(www|m|vm|vt)\./, '');
  } catch {
    return null;
  }
  if (host === 'youtube.com' || host === 'youtu.be') return 'youtube';
  if (host === 'tiktok.com') return 'tiktok';
  return null;
}

// Mirrors extractYouTubeID() in ThumbnailLoader.swift: any other URL shape
// leaves the card spinning forever with no thumbnail.
const hasYouTubeId = u => /(v=|youtu\.be\/|\/shorts\/)[A-Za-z0-9_-]{11}/.test(u);

function validate(v, i) {
  const errs = [];
  if (typeof v.title !== 'string' || !v.title.trim()) errs.push('title must be a non-empty string');
  const source = typeof v.url === 'string' ? sourceOf(v.url.trim()) : null;
  if (!source) errs.push('url must be an https YouTube or TikTok link');
  if (source === 'youtube' && !hasYouTubeId(v.url)) {
    errs.push('YouTube url must be a watch?v=, youtu.be/ or /shorts/ link (needed for the thumbnail)');
  }
  // An unknown category makes the app drop the doc silently.
  if (!CATEGORIES.includes(v.category)) errs.push(`category must be one of: ${CATEGORIES.join(', ')}`);
  if (v.order !== undefined && !Number.isInteger(v.order)) errs.push('order must be a whole number');
  if (errs.length) throw new Error(`input[${i}] ("${v.title || '?'}"):\n    - ${errs.join('\n    - ')}`);
}

// YouTube's public oEmbed endpoint fails for removed or private videos. TikTok's
// can answer 200 with no thumbnail even for a made-up video id (seen 2026-12-05),
// so that case only warns: open the link yourself to confirm it. The app takes
// TikTok thumbnails from this same endpoint.
async function checkVideo(url, source) {
  const base = source === 'tiktok'
    ? 'https://www.tiktok.com/oembed?url='
    : 'https://www.youtube.com/oembed?format=json&url=';
  try {
    const res = await fetch(base + encodeURIComponent(url), { signal: AbortSignal.timeout(30000) });
    if (!res.ok) return { status: 'FAIL', detail: `http=${res.status}` };
    const body = await res.json();
    if (source === 'tiktok' && !body.thumbnail_url) {
      return { status: 'WARN', detail: 'TikTok returned no thumbnail; open the link to confirm the video' };
    }
    return { status: 'OK', detail: body.title || '(no title)' };
  } catch (e) {
    return { status: 'FAIL', detail: e.message };
  }
}

(async () => {
  const input = require(inputPath);
  if (!Array.isArray(input) || input.length === 0) throw new Error(`${inputPath} must be a non-empty array`);
  input.forEach(validate);

  const database = db();
  const collection = database.collection('videos');
  const snap = await collection.get();
  const existing = snap.docs.map(d => ({ id: d.id, ...d.data() }));
  const orders = existing.map(d => d.order).filter(n => typeof n === 'number');
  const minOrder = orders.length ? Math.min(...orders) : 1;
  console.log(`existing: ${snap.size} videos · min order=${minOrder}`);
  [...existing]
    .sort((a, b) => a.order - b.order)
    .forEach(d => console.log(`  ${d.id}  order=${d.order}  [${d.category}] ${d.title}`));

  const urls = new Set(existing.map(d => d.url));
  const n = input.length;
  const planned = input.map((v, i) => {
    const url = v.url.trim();
    if (urls.has(url)) throw new Error(`input[${i}]: this url is already in the collection (or listed twice): ${url}`);
    urls.add(url);
    return {
      ref: collection.doc(),
      data: {
        title: v.title.trim(),
        url,
        source: sourceOf(url),
        category: v.category,
        order: v.order !== undefined ? v.order : minOrder - (n - i),
        isVisible: true,
      },
    };
  });

  console.log('\n=== LINK CHECK ===');
  let badLinks = 0;
  for (const p of planned) {
    const r = await checkVideo(p.data.url, p.data.source);
    if (r.status === 'FAIL') badLinks++;
    console.log(`  ${r.status.padEnd(4)} ${p.data.url}\n       ${r.detail}`);
  }

  console.log('\n=== PLANNED WRITES (top of list = top of app) ===');
  planned.forEach(p => console.log(
    `\norder=${p.data.order}  source=${p.data.source}  category=${p.data.category}\n` +
    `  title: ${p.data.title}\n  url:   ${p.data.url}`
  ));

  if (!COMMIT) {
    console.log('\n*** DRY RUN — nothing written. Re-run with --commit to apply. ***');
    process.exit(0);
  }
  if (badLinks) {
    console.error('\nREFUSING to commit: fix the failing links first, or drop those videos.');
    process.exit(1);
  }

  const batch = database.batch();
  planned.forEach(p => batch.create(p.ref, p.data));
  await batch.commit();
  console.log(`\n✅ wrote ${planned.length} video(s).`);

  const after = await collection.orderBy('order').limit(n + 3).get();
  console.log('\nverified — first videos by order now:');
  after.forEach(d => console.log(`  ${d.id}  order=${d.data().order}  ${d.data().title}`));
  process.exit(0);
})().catch(e => { console.error('\nERROR: ' + e.message); process.exit(1); });
