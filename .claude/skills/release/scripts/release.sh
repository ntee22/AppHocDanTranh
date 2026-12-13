#!/bin/bash
# Builds test releases of the app: iOS to TestFlight, Android to a signed .aab for Play.
#
#   release.sh bump [--version X.Y.Z]   raise both build numbers (and the version, if given)
#   release.sh ios                       archive, check, upload to TestFlight
#   release.sh android                   bundle, check, copy the .aab to exports/android
#
# ANDROID_DIR points at the Android project (default: the AppHocDanTranh-android worktree).
set -euo pipefail

ROOT=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
APP=HocDanTranh-Guzheng-DanThanh
PBX=$ROOT/$APP/$APP.xcodeproj/project.pbxproj
ANDROID_DIR=${ANDROID_DIR:-$(dirname "$ROOT")/AppHocDanTranh-android/android}
GRADLE=$ANDROID_DIR/app/build.gradle.kts

fail() { echo "STOP: $*" >&2; exit 1; }

ios_build() { python3 - "$PBX" <<'E'
import re,sys; print(max(int(v) for v in re.findall(r'CURRENT_PROJECT_VERSION = (\d+);', open(sys.argv[1]).read())))
E
}
ios_version() { python3 - "$PBX" <<'E'
import re,sys
vs=re.findall(r'MARKETING_VERSION = ([\d.]+);', open(sys.argv[1]).read())
print(max(vs, key=lambda v: [int(x) for x in v.split('.')]))
E
}
android_code() { sed -nE 's/^ *versionCode = ([0-9]+).*/\1/p' "$GRADLE"; }
android_name() { sed -nE 's/^ *versionName = "([^"]+)".*/\1/p' "$GRADLE"; }

cmd=${1:-}; shift || true
case "$cmd" in
bump)
  [ -f "$GRADLE" ] || fail "no Android project at $ANDROID_DIR (set ANDROID_DIR)"
  new_version=""
  [ "${1:-}" = "--version" ] && new_version=${2:?"--version needs X.Y.Z"}
  python3 - "$PBX" "$new_version" <<'E'
import re,sys
p,new=sys.argv[1],sys.argv[2]; s=open(p).read()
# Only the app's own targets carry the highest numbers; helper targets stay at 1 / 1.0.
b=max(int(v) for v in re.findall(r'CURRENT_PROJECT_VERSION = (\d+);', s))
s=s.replace(f'CURRENT_PROJECT_VERSION = {b};', f'CURRENT_PROJECT_VERSION = {b+1};')
if new:
    vs=re.findall(r'MARKETING_VERSION = ([\d.]+);', s)
    old=max(vs, key=lambda v: [int(x) for x in v.split('.')])
    s=s.replace(f'MARKETING_VERSION = {old};', f'MARKETING_VERSION = {new};')
open(p,'w').write(s)
E
  python3 - "$GRADLE" "$new_version" <<'E'
import re,sys
p,new=sys.argv[1],sys.argv[2]; s=open(p).read()
s=re.sub(r'(versionCode = )(\d+)', lambda m: m[1]+str(int(m[2])+1), s, count=1)
if new: s=re.sub(r'versionName = "[^"]+"', f'versionName = "{new}"', s, count=1)
open(p,'w').write(s)
E
  echo "iOS $(ios_version) ($(ios_build))   Android $(android_name) ($(android_code))"
  ;;

ios)
  V=$(ios_version); B=$(ios_build); N=$ROOT/build/release-$V-$B
  mkdir -p "$N"
  cat > "$N/UploadOptions.plist" <<'E'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>destination</key><string>upload</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
	<key>method</key><string>app-store-connect</string>
	<key>signingStyle</key><string>automatic</string>
	<key>stripSwiftSymbols</key><true/>
	<key>teamID</key><string>2544YU86PY</string>
	<key>testFlightInternalTestingOnly</key><false/>
	<key>uploadSymbols</key><true/>
</dict>
</plist>
E
  echo "Archiving iOS $V ($B)…"
  xcodebuild -project "$ROOT/$APP/$APP.xcodeproj" -scheme "$APP" -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$N/app.xcarchive" archive > "$N/archive.log" 2>&1 \
    || { grep -E 'error:' "$N/archive.log" | head; fail "archive failed, see $N/archive.log"; }
  A=$(ls -d "$N"/app.xcarchive/Products/Applications/*.app)
  E=$A/$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$A/Info.plist")
  # Debug switches must be compiled out, and only the free pages may ship.
  ! strings - "$E" | grep -qE 'simulatePurchased|bookPages|00c0ffee' || fail "debug switches found in the release binary"
  ! ls "$A" | grep -qE '^[0-9]{3}\.jpg$' || fail "full book pages found in the app"
  ! ls "$A" | grep -E '^preview-' | grep -vqE '^preview-00[1-9]\.jpg$' || fail "a preview page past page 9 is in the app"
  echo "Uploading to TestFlight…"
  xcodebuild -exportArchive -archivePath "$N/app.xcarchive" -exportOptionsPlist "$N/UploadOptions.plist" \
    -exportPath "$N/upload" -allowProvisioningUpdates > "$N/upload.log" 2>&1 \
    || { grep -E 'error' "$N/upload.log" | head; fail "upload failed, see $N/upload.log"; }
  grep -q 'Upload succeeded' "$N/upload.log" || fail "no 'Upload succeeded' in $N/upload.log"
  echo "OK: iOS $V ($B) is on TestFlight"
  ;;

android)
  [ -f "$GRADLE" ] || fail "no Android project at $ANDROID_DIR (set ANDROID_DIR)"
  [ -f "$ANDROID_DIR/keystore.properties" ] || fail "keystore.properties missing: the bundle would be unsigned"
  SRC=$ANDROID_DIR/app/src
  ! grep -rq 'TEMP-CAPTURE' "$SRC" || fail "a temporary TEMP-CAPTURE change is still in the code"
  grep -rq 'addFlags(WindowManager.LayoutParams.FLAG_SECURE)' "$SRC/main" || fail "screenshot blocking (FLAG_SECURE) is gone"
  V=$(android_name); C=$(android_code)
  echo "Bundling Android $V ($C)…"
  LOG=$ROOT/build/android-$V-$C.log; mkdir -p "$ROOT/build"
  (cd "$ANDROID_DIR" && ./gradlew -q bundleRelease) > "$LOG" 2>&1 || { grep '^e:' "$LOG" | head; fail "bundle failed, see $LOG"; }
  AAB=$ANDROID_DIR/app/build/outputs/bundle/release/app-release.aab
  ! unzip -l "$AAB" | grep -E 'assets/book/' | grep -vqE 'preview-00[1-9]\.jpg|toc\.json|/$' || fail "a book file other than pages 1-9 and the contents is in the bundle"
  keytool -printcert -jarfile "$AAB" 2>/dev/null | grep -q 'CN=ntee22' || fail "bundle is not signed with the upload key"
  OUT=$ROOT/exports/android/HocDanTranh-Android-$V-$C.aab
  mkdir -p "$(dirname "$OUT")"; cp "$AAB" "$OUT"
  echo "OK: $OUT ($(du -h "$OUT" | cut -f1))"
  ;;

*) sed -n '2,8p' "$0"; exit 2 ;;
esac
