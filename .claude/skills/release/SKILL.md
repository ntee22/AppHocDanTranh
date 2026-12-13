---
name: release
description: Use when the owner asks to put a new test build of the Dan Thanh Guzheng app up on both platforms — "up lên 2 bên cho mình test", "release", "đưa lên TestFlight / Internal testing", or after a round of fixes they want to try on their phones. iOS goes to TestFlight, Android to the Play internal testing track. Not for submitting to App Store review or a Play production rollout.
---

# Release a test build

## Overview

One test build on both platforms: raise the build numbers, build iOS and upload it to
TestFlight, bundle Android, publish it to Play **internal testing**, commit the bumps.
`scripts/release.sh` does the builds and the safety checks; the Play Console steps are in
the browser.

The owner asked for test builds by invoking this, so uploading to TestFlight and
publishing to internal testing need no further yes. Anything past that does: App Store
review, Play closed/open/production tracks, pushing branches.

## Before you start

- Commit or stash code changes first: the release must be built from committed code.
- The Android project is the `AppHocDanTranh-android` worktree next to this repo; set
  `ANDROID_DIR` if it lives somewhere else. Its `keystore.properties` is gitignored and
  must exist, or the bundle comes out unsigned.
- Run the unit tests on both sides if this round changed code (see each repo's notes).

## Steps

1. **Raise the build numbers.** `bash .claude/skills/release/scripts/release.sh bump`.
   Add `--version X.Y.Z` only when the owner wants a new version name. It prints both
   new numbers; say them to the owner.
2. **iOS, in the background** (archive + upload takes a few minutes):
   `release.sh ios`. It stops before uploading if the binary still has the debug switches
   (`-simulatePurchased`, `-bookPages`, the `00c0ffee` watermark) or carries any book page
   past page 9. Warnings about missing Firebase dSYMs are normal.
3. **Android, meanwhile:** `release.sh android`. It stops if FLAG_SECURE is gone, a
   `TEMP-CAPTURE` change is left in the code, the bundle has a book file other than
   preview pages 1–9 and `toc.json`, or it is not signed with the upload key. It copies the
   bundle to `exports/android/HocDanTranh-Android-<version>-<code>.aab`.
4. **Play Console** (Claude in Chrome), internal testing track:
   `https://play.google.com/console/u/0/developers/5544979164771419273/app/4973240462785673715/tracks/internal-testing`
   - Click **Tạo bản phát hành mới**.
   - The .aab is over Chrome's 10 MB upload limit: reveal the file in Finder
     (`reveal_path`) and ask the owner to drag it onto **Hãy thả gói ứng dụng vào đây**.
     Wait for their word, then check the bundle row shows the new `<code> (<version>)`.
   - Release notes: replace the textarea with
     `<vi>\n<one Vietnamese line on what changed>\n</vi>`.
   - **Tiếp theo**, then read the review page. "Thay đổi đối với thiết bị được hỗ trợ"
     with 0 devices lost is harmless. Anything that drops devices or is an error: stop
     and tell the owner.
   - **Lưu và xuất bản**, confirm **Lưu và xuất bản** in the dialog, and check the track
     shows the new release as published.
5. **Commit the bumps** in each checkout, only the version files:
   `HocDanTranh-Guzheng-DanThanh/HocDanTranh-Guzheng-DanThanh.xcodeproj/project.pbxproj`
   (`chore(ios): build N`) and `android/app/build.gradle.kts`
   (`chore(android): vX.Y.Z (N)`). Do not push.
6. **Tell the owner**: both numbers, TestFlight takes ~10–15 minutes to process, Play
   internal testing usually reaches the phone within the hour.

## Never

- Never stage `exports/`, `build/`, the owner's notes and screenshots, or
  `keystore.properties`. Stage files by name, never `git add -A`.
- Never commit full book pages (10–113), the source PDF, signing keys, API tokens or
  cloud account IDs.
- Never submit for App Store review or promote past internal testing without the owner's
  explicit yes in this conversation.

## When it goes wrong

| Symptom | Cause / fix |
|---|---|
| `archive failed` with signing errors | Xcode account signed out: ask the owner to open Xcode › Settings › Accounts. |
| Upload says the build number was already used | A build with that number exists: run `bump` again. |
| `keystore.properties missing` | Wrong `ANDROID_DIR`, or a fresh checkout: the file lives only on the owner's Mac. |
| Play: "Version code N has already been used" | Same as iOS: `bump` and rebuild Android. |
| Play sign-in or wrong account | Owner's account is the Play developer account; ask them to switch in Chrome. |
