# Premium video IAP (iOS first) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a buyer purchase "Sứ Thanh Hoa" (`song_suthanhhoa_combo`, 299.000 ₫) on iOS and watch the full video and beat, testable end to end at zero cost before the backend exists.

**Architecture:** StoreKit 2 gates the UI. A `PlaybackService` protocol returns signed playback URLs; a `MockPlaybackService` (DEBUG only, public sample HLS) is used until the Firebase Cloud Function exists, then `RemotePlaybackService` replaces it. Release builds keep `iapEnabled = false` until the build that ships IAP.

**Tech Stack:** SwiftUI, StoreKit 2, AVKit, StoreKit Configuration file (`DanThanhStore.storekit`), later Firebase Cloud Functions + Cloudflare Stream signed tokens.

**Spec:** `docs/premium-video-plan.md` (sections 1, 3B, 3C, 4)

## Global Constraints

- Repo is public: never commit Cloudflare account ID, video/beat UIDs, API tokens, signing key, Access Keys. UIDs live only in the server config.
- Product ID: `song_suthanhhoa_combo`, Non-Consumable. Price: 299.000 ₫ (Vietnam base). In-app price text always comes from `Product.displayPrice` (never hard-code a dollar figure).
- `FeatureFlags.iapEnabled` stays compile-time (guideline 2.3.1). Release/TestFlight/App Store builds stay `false` until the IAP build.
- `player.allowsExternalPlayback = false` stays. Watermark is an anonymous ID, never an email.
- Do not touch `project.pbxproj` changes the user already has uncommitted unless a task needs a new file added to the target.

## Review Focus

- Purchase cancelled or Ask-to-Buy pending: UI returns to the buy button, no error alert.
- Reinstall / second device: `Restore Purchases` brings the entitlement back and the video unlocks.
- Offline when opening a purchased song: clear retry message, no crash, no blank black player.
- Screen recording starts mid-playback: video pauses and is covered; resumes only when recording stops.
- StoreKit returns no product (not yet approved / bad network): buy button shows "unavailable, retry", not a blank price.

---

### Task 1: Product ID, test config, DEBUG-on flag

**Files:**
- Modify: `Managers/PaymentManager.swift` (add to `IAPProductID` and `IAPProductID.all`)
- Modify: `Utilities/FeatureFlags.swift`
- Modify: `DanThanhStore.storekit`

**Interfaces:**
- Produces: `IAPProductID.songSuThanhHoaCombo: String` (`"song_suthanhhoa_combo"`); `FeatureFlags.iapEnabled` is `true` in DEBUG, `false` otherwise.

- [ ] **Step 1:** Add `songSuThanhHoaCombo` to `IAPProductID` and to `all`.
- [ ] **Step 2:** In `FeatureFlags`, define `iapEnabled` with `#if DEBUG` true `#else` false. Update the doc comment: DEBUG is on so StoreKit testing works; Release must be flipped by hand in the IAP build.
- [ ] **Step 3:** Add a `NonConsumable` entry to `DanThanhStore.storekit`: productID/internalID `song_suthanhhoa_combo`, `displayPrice` `"299000"`, locale `vi_VN`, displayName "Sứ Thanh Hoa", plus an `en_US` localization. Set the storefront in the file's settings to Vietnam (VN) so the price renders as 299.000 ₫.
- [ ] **Step 4:** Edit the app scheme: Run → Options → StoreKit Configuration = `DanThanhStore.storekit`. (Scheme is not shared in git; this is a local Xcode step.)
- [ ] **Step 5:** Build, run in simulator. Expected: Debug build compiles; `PaymentManager.shared.products` contains the new product (log it once).
- [ ] **Step 6:** Commit `feat(ios): add Su Thanh Hoa product and DEBUG-on IAP flag`.

### Task 2: Purchase flow in the detail view

**Files:**
- Modify: `Views/PremiumSongDetailView.swift` (`buyBar`)
- Modify: `Managers/PaymentManager.swift` (add `hasPurchased(song:)`)

**Interfaces:**
- Consumes: `PaymentManager.purchase(_ productID: String) async throws`, `product(for:)`, `restorePurchases()`.
- Produces: `PaymentManager.hasPurchased(_ song: PremiumSong) -> Bool` (checks `song.productID`, or `lifetimeAll`).

- [ ] **Step 1:** Define `hasPurchased(_ song:)`.
- [ ] **Step 2:** `buyBar` states: not for sale (existing "Sắp mở bán"); loading product; unavailable + retry (Review Focus 5); buy button showing `product.displayPrice` ("Mở khóa · 299.000 ₫"); purchased (button becomes "Xem video" and leads to Task 4). Tapping buy calls `PaymentManager.purchase`; cancel/pending show nothing (Review Focus 1); real errors show an alert with `errorDescription`.
- [ ] **Step 3:** Add a "Khôi phục giao dịch" text button under the buy bar (needed for review and Review Focus 2).
- [ ] **Step 4:** Verify in simulator with the StoreKit config: buy succeeds → state flips to purchased; Xcode ▸ Debug ▸ StoreKit ▸ Manage Transactions → delete the transaction → reopen app → locked again; Restore re-unlocks.
- [ ] **Step 5:** Commit `feat(ios): purchase and restore for premium songs`.

### Task 3: PlaybackService with DEBUG mock

**Files:**
- Create: `Managers/PlaybackService.swift`
- Modify: `Managers/VideoManager.swift` (remove the fake `customer-…` URL)
- Modify: `Models/PremiumSong.swift` (drop `fullVideoID`/`beatURL`-style fields if present; keep `id` as `songId`)

**Interfaces:**
- Produces:
  ```swift
  enum PlaybackKind { case video, beat }
  struct PlaybackGrant { let url: URL; let watermarkID: String }
  protocol PlaybackService { func grant(songId: String, kind: PlaybackKind) async throws -> PlaybackGrant }
  struct MockPlaybackService: PlaybackService   // DEBUG only
  enum PlaybackServiceProvider { static var current: PlaybackService }
  ```
- `watermarkID` = first 8 hex chars of SHA256 of the StoreKit `originalID` for the entitlement (anonymous).

- [ ] **Step 1:** Define the protocol, `PlaybackGrant`, `PlaybackKind`.
- [ ] **Step 2:** `MockPlaybackService` returns a public sample HLS URL (Apple's bipbop test stream) for both kinds and a watermark ID computed from the entitlement's `originalID`. Wrap in `#if DEBUG`. `PlaybackServiceProvider.current` returns the mock in DEBUG; in Release it returns a service that throws `VideoManager.VideoError.unauthorized` until Task 7 lands.
- [ ] **Step 3:** Remove the placeholder body of `fetchSignedVideoURL`; `VideoManager` only creates players (`createSecurePlayer`).
- [ ] **Step 4:** Build. Expected: compiles with no references to the deleted placeholder.
- [ ] **Step 5:** Commit `refactor(ios): PlaybackService seam with DEBUG mock`.

### Task 4: Purchased viewing screen (video + beat) and capture protection

**Files:**
- Create: `Views/PremiumSongPlayerView.swift`
- Modify: `Views/Components/SecureVideoPlayer.swift`
- Modify: `Views/PremiumSongDetailView.swift` (navigate on "Xem video")

**Interfaces:**
- Consumes: `PlaybackServiceProvider.current.grant(songId:kind:)`, `PremiumSong.id`.
- Produces: `SecureVideoPlayer(grant: PlaybackGrant, isPortrait: Bool)` (replaces `videoID` + `watermarkEmail` init); `PremiumSongPlayerView(song: PremiumSong)`.

- [ ] **Step 1:** Change `SecureVideoPlayer` to take a `PlaybackGrant`; show `grant.watermarkID` as the dynamic watermark; remove the `watermarkEmail` TODO.
- [ ] **Step 2:** Observe `UIScreen.capturedDidChangeNotification` / `UIScreen.main.isCaptured`; when true pause and overlay an opaque "Không thể xem khi đang quay màn hình" cover; resume only after `isCaptured` returns to false (Review Focus 4).
- [ ] **Step 3:** `PremiumSongPlayerView`: segmented switch "Video | Beat". Video uses `SecureVideoPlayer` portrait. Beat plays with `AVPlayer` from its grant, with the picture hidden and a static cover. Loading, error and retry states reuse the existing views; offline shows the retry message (Review Focus 3).
- [ ] **Step 4:** Verify in simulator: purchased song plays mock stream, watermark ID is visible and moving; Simulator ▸ Device ▸ screen recording not available, so verify `isCaptured` handling on the physical iPhone with Control Center → Screen Recording.
- [ ] **Step 5:** Commit `feat(ios): premium video and beat player with capture protection`.

### Task 5: Test pass (no cost)

**Files:** none (verification, results noted in `docs/premium-video-plan.md`)

- [ ] **Step 1:** Simulator with StoreKit config: buy, cancel, restore, delete transaction, offline (Network Link Conditioner / airplane mode) on a purchased song. Use Debug ▸ StoreKit ▸ "Fail Transactions" to see the error alert.
- [ ] **Step 2:** Physical iPhone, Xcode run (StoreKit config still applies, no real money): repeat buy and screen-recording test.
- [ ] **Step 3:** Record results in the plan doc. Expected: all five Review Focus lines pass.

### Task 6: Store setup and release docs

**Files:**
- Modify: `docs/premium-video-plan.md` (tick done items, add the checklist below)
- Create: `docs/release-notes/v1.4.0.md` (reviewer notes, price table)

- [ ] **Step 1:** Checklist in the doc: sign Paid Applications Agreement, bank and tax; create `song_suthanhhoa_combo` in App Store Connect (Non-Consumable, VN base price 299.000 ₫, localizations vi/en, review screenshot); join App Store Small Business Program.
- [ ] **Step 2:** Reviewer notes: where the buy button is, that Restore exists, that sandbox purchase unlocks video, sandbox purchases are accepted by the server.
- [ ] **Step 3:** Commit `docs: IAP store setup and v1.4.0 reviewer notes`.

### Task 7: Backend `getPlaybackToken` (blocked on Blaze + Stream signing key)

**Files:** `functions/` (new, `firebase init functions`), `firestore.rules`, `RemotePlaybackService.swift`

**Interfaces:**
- Produces: HTTPS callable `getPlaybackToken({songId, kind, signedTransactionJWS}) -> {url, watermarkID}`; `RemotePlaybackService: PlaybackService`.

- [ ] **Step 1:** Function verifies the JWS (accept Sandbox and Production), writes entitlement to a server-only Firestore collection, signs a Stream token (1–2 h), and maps `songId` to UID from server config.
- [ ] **Step 2:** Add `RemotePlaybackService` and switch `PlaybackServiceProvider.current` to it for Release; keep the mock for DEBUG only when no backend is configured.
- [ ] **Step 3:** Verify with a sandbox purchase on TestFlight. Commit.

### Task 8: Android (separate plan after iOS ships)

`android/` is untracked and has no billing or premium catalog yet. Do after Task 7 as its own plan: catalog, Play Billing, `FLAG_SECURE`, same Cloud Function.

---

## Self-review

- Spec coverage: product ID (1), purchase UI (2), signed URL seam (3), watermark and capture (4), test (5), store setup (6), backend (7), Android (8). Pricing and test-without-cost are covered in Tasks 1 and 5.
- Type consistency: `PlaybackGrant`, `PlaybackKind`, `PlaybackService`, `PlaybackServiceProvider.current` are the same names across Tasks 3, 4, 7.
- Tasks 1–6 need no backend and no Cloudflare credentials; Task 7 is the only one blocked on the user's accounts.
