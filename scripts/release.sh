#!/usr/bin/env bash
# Builds the Koppsa release: a Release build, signed ad-hoc, verified, packed into dist/Koppsa-<version>.dmg with
# the install window of design/app/52-Install-DMG.dc.html, plus its SHA-256 and dist/latest.json for the update
# check (doc 08, section 12). Build plan I2.
#
#   scripts/release.sh
#
# It uploads nothing and pushes nothing. It starts from a clean build folder every time, so running it again gives
# the same result, and it stops at the first error with a message saying what failed.
#
# Needs: Xcode, xcodegen (Homebrew), python3. The DMG's .DS_Store (window size, icon positions, background) is
# written by dmgbuild (pip), installed on first use into build/release-tools/venv; no Finder window is opened.
set -euo pipefail

VERSION="1.0.0"
BUILD="1"
DMGBUILD_VERSION="2.0.0"
DMG_URL_BASE="https://koppsa.com/releases"
MINIMUM_MACOS="14.0"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

step() { printf '\n==> %s\n' "$*"; }
fail() { printf '\nrelease.sh: %s\n' "$*" >&2; exit 1; }
trap 'printf "\nrelease.sh: stopped: \"%s\" failed (line %s, exit %s)\n" "$BASH_COMMAND" "$LINENO" "$?" >&2' ERR

OUT="build/release"
DERIVED="$OUT/DerivedData"
APP="$OUT/Koppsa.app"
DIST="dist"
DMG="$DIST/Koppsa-$VERSION.dmg"
DSYM_ZIP="$DIST/Koppsa-$VERSION.dSYM.zip"
NOTES="docs/release-notes/$VERSION.md"
ENTITLEMENTS="App/Koppsa.entitlements"
VENV="build/release-tools/venv"

# 1. Version and build: project.yml must say what this release is.
step "Checking the version in project.yml"
yml_version=$(sed -nE 's/^ *MARKETING_VERSION: *"?([^"]*)"? *$/\1/p' project.yml)
yml_build=$(sed -nE 's/^ *CURRENT_PROJECT_VERSION: *"?([^"]*)"? *$/\1/p' project.yml)
[[ "$yml_version" == "$VERSION" ]] || fail "project.yml MARKETING_VERSION is '$yml_version', expected '$VERSION'."
[[ "$yml_build" == "$BUILD" ]] || fail "project.yml CURRENT_PROJECT_VERSION is '$yml_build', expected '$BUILD'."
[[ -f "$NOTES" ]] || fail "$NOTES is missing."
command -v xcodegen >/dev/null || fail "xcodegen is not installed (brew install xcodegen)."
echo "Koppsa $VERSION ($BUILD)"

# 2. A clean Release build. The dSYM is written next to the app, never inside it.
step "Building Release into a clean $OUT"
rm -rf "$OUT" "$DMG" "$DMG.sha256" "$DSYM_ZIP" "$DIST/latest.json"
mkdir -p "$OUT" "$DIST"
xcodegen generate --quiet
xcodebuild build \
  -project Koppsa.xcodeproj \
  -scheme Koppsa \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED" \
  DEBUG_INFORMATION_FORMAT=dwarf-with-dsym \
  DEPLOYMENT_POSTPROCESSING=YES \
  STRIP_INSTALLED_PRODUCT=YES \
  COPY_PHASE_STRIP=YES \
  -quiet || fail "xcodebuild failed."
PRODUCTS="$DERIVED/Build/Products/Release"
[[ -d "$PRODUCTS/Koppsa.app" ]] || fail "the build left no Koppsa.app in $PRODUCTS."
[[ -d "$PRODUCTS/Koppsa.app.dSYM" ]] || fail "the build left no Koppsa.app.dSYM in $PRODUCTS."
ditto "$PRODUCTS/Koppsa.app" "$APP"
ditto -c -k --keepParent "$PRODUCTS/Koppsa.app.dSYM" "$DSYM_ZIP"
if [[ -n "$(find "$APP" -name '*.dSYM' -print -quit)" ]]; then fail "a dSYM ended up inside the app."; fi
load_commands=$(otool -l "$APP/Contents/MacOS/Koppsa")
if [[ "$load_commands" == *__DWARF* ]]; then fail "the app's binary carries DWARF debug info."; fi
echo "dSYM: $DSYM_ZIP"

# 3. Ad-hoc signature with the hardened runtime and the app's entitlements.
step "Signing ad-hoc"
xattr -cr "$APP"
codesign --force --deep --options runtime --sign - --entitlements "$ENTITLEMENTS" "$APP" \
  || fail "codesign failed."

# 4. Verification.
step "Verifying the app"
codesign --verify --deep --strict --verbose=2 "$APP" || fail "codesign --verify failed."
signature=$(codesign -dvv "$APP" 2>&1)
[[ "$signature" == *"flags=0x10002(adhoc,runtime)"* && "$signature" == *"Signature=adhoc"* ]] \
  || fail "the signature is not ad-hoc with the hardened runtime."
codesign -d --entitlements - --xml "$APP" 2>/dev/null > "$OUT/signed-entitlements.plist"
python3 - "$ENTITLEMENTS" "$OUT/signed-entitlements.plist" <<'PY' || fail "the signed entitlements differ from $ENTITLEMENTS."
import plistlib, sys
want = plistlib.load(open(sys.argv[1], "rb"))
got = plistlib.load(open(sys.argv[2], "rb"))
if want != got:
    print(f"expected {want}\n     got {got}", file=sys.stderr)
    sys.exit(1)
print("entitlements:", ", ".join(sorted(k for k, v in got.items() if v)))
PY
plist="$APP/Contents/Info.plist"
app_version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$plist")
app_build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$plist")
[[ "$app_version" == "$VERSION" && "$app_build" == "$BUILD" ]] \
  || fail "Info.plist says $app_version ($app_build), expected $VERSION ($BUILD)."
echo "Info.plist: $app_version ($app_build)"
# library.bin: built again from library/ and compared with the one in the app.
TOOL_ENV=(env -u ARCHS -u SDKROOT -u MACOSX_DEPLOYMENT_TARGET)
"${TOOL_ENV[@]}" swift build -c release --package-path Tools --product library-build >/dev/null \
  || fail "library-build did not build."
bin_dir=$("${TOOL_ENV[@]}" swift build -c release --package-path Tools --show-bin-path)
"$bin_dir/library-build" "$ROOT" "$OUT/library.bin" >/dev/null || fail "library-build failed."
bundled_hash=$(shasum -a 256 "$APP/Contents/Resources/library.bin" | cut -d' ' -f1)
built_hash=$(shasum -a 256 "$OUT/library.bin" | cut -d' ' -f1)
[[ "$bundled_hash" == "$built_hash" ]] \
  || fail "the app's library.bin ($bundled_hash) is not the one library/ builds ($built_hash)."
echo "library.bin: $bundled_hash"
[[ -f "$APP/Contents/Resources/Assets.car" ]] || fail "the app has no Assets.car."
assets=$(assetutil --info "$APP/Contents/Resources/Assets.car" 2>/dev/null)
[[ "$assets" == *'"Name" : "AppIcon"'* ]] || fail "AppIcon is not in the app's asset catalog."
[[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleIconName" "$plist" 2>/dev/null)" == "AppIcon" ]] \
  || fail "Info.plist does not name AppIcon."
echo "AppIcon: present"

# 5. The install window's background and icon positions, from the design's numbers.
step "Rendering the install window"
swift scripts/render-dmg-background.swift "$OUT/dmg" || fail "the background did not render."

# 6. The DMG.
step "Building $DMG"
if [[ ! -x "$VENV/bin/dmgbuild" ]] || [[ "$("$VENV/bin/python" -c 'import importlib.metadata as m; print(m.version("dmgbuild"))' 2>/dev/null)" != "$DMGBUILD_VERSION" ]]; then
  echo "Installing dmgbuild $DMGBUILD_VERSION into $VENV"
  rm -rf "$VENV"
  python3 -m venv "$VENV" || fail "could not make a Python venv."
  "$VENV/bin/pip" install --quiet --disable-pip-version-check "dmgbuild==$DMGBUILD_VERSION" \
    || fail "could not install dmgbuild $DMGBUILD_VERSION."
fi
# Audit 3, D88 (screen 52): the volume, and so the install window's title, says which release it is ("Koppsa 1.0").
VOLUME="Koppsa $(echo "$VERSION" | sed -E 's/\.0$//')"
"$VENV/bin/dmgbuild" -s scripts/dmg-settings.py -D app="$APP" -D background="$OUT/dmg" "$VOLUME" "$DMG" \
  || fail "dmgbuild failed."
hdiutil verify "$DMG" >/dev/null || fail "hdiutil verify failed."
# The app inside the image: no extended attributes on the bundle, a signature that still verifies strictly.
MNT="$OUT/verify-mount"
mkdir -p "$MNT"
hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MNT" "$DMG" >/dev/null || fail "could not mount $DMG."
verify_inside=0
codesign --verify --deep --strict "$MNT/Koppsa.app" 2>/dev/null || verify_inside=$?
[[ "$(readlink "$MNT/Applications")" == "/Applications" ]] || verify_inside=1
hdiutil detach "$MNT" -quiet || fail "could not detach $MNT."
[[ $verify_inside -eq 0 ]] || fail "the app inside the DMG does not verify, or the Applications link is wrong."
format=$(diskutil image info "$DMG" | sed -nE 's/^Image Format: (.*)$/\1/p')
[[ "$format" == "UDZO" ]] || fail "the DMG's format is '$format', expected UDZO."

# 7. Checksum and the update check's latest.json.
step "Writing the checksum and latest.json"
(cd "$DIST" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
sha=$(cut -d' ' -f1 "$DMG.sha256")
python3 - "$NOTES" "$DIST/latest.json" "$VERSION" "$BUILD" "$(date +%F)" "$DMG_URL_BASE/$(basename "$DMG")" "$sha" "$MINIMUM_MACOS" <<'PY' \
  || fail "could not write latest.json."
import json, sys
notes_path, out, version, build, released, dmg, sha, minimum = sys.argv[1:]
notes = [line.strip() for line in open(notes_path, encoding="utf-8") if line.strip()]
if not 1 <= len(notes) <= 12:
    sys.exit(f"{notes_path} has {len(notes)} lines")
release = {"version": version, "build": int(build), "released": released, "notes": notes, "dmg": dmg,
           "sha256": sha, "minimumMacOS": minimum}
with open(out, "w", encoding="utf-8") as f:
    json.dump(release, f, ensure_ascii=False, indent=2)
    f.write("\n")
PY

step "Done"
ls -l "$DMG" "$DMG.sha256" "$DSYM_ZIP" "$DIST/latest.json"
echo "sha256: $sha"
