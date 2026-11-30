#!/usr/bin/env bash
# Builds an installable Knightly APK for sideloading onto a phone, the same way every time.
# (Store uploads are app bundles: `flutter build appbundle --release`.)
#
#   scripts/build-apk.sh            bump the build number, test, build, copy to dist/
#   scripts/build-apk.sh --install  ...and install it on the connected phone with adb
#   scripts/build-apk.sh --no-bump  keep the current version (rebuild the same number)
#
# Why this exists: Android refuses to install an APK over a copy already on
# the phone ("App not installed") if either
#   - its versionCode is lower. Flutter gives a split-per-ABI build
#     versionCode 2000+N (arm64) but a universal build plain N, so switching
#     between the two looks like a downgrade; or
#   - it is signed with a different key. Sideloaded builds are signed with
#     the debug keystore (~/.android/debug.keystore), which is different on
#     every machine, so an APK built anywhere else will not install over one
#     built here, and the other way round.
# This script always builds split-per-ABI, always bumps N first, and checks
# both the versionCode and the signing key before it hands over a file.
# The native libraries are compressed to keep the file under the 30 MiB chat
# attachment limit.
set -euo pipefail
cd "$(dirname "$0")/.."

bump=1
install=0
for arg in "$@"; do
  case "$arg" in
    --no-bump) bump=0 ;;
    --install) install=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

# --- toolchain -------------------------------------------------------------
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tool() { ls -d "$sdk"/build-tools/*/"$1" 2>/dev/null | sort -V | tail -1; }
if ! command -v java >/dev/null || ! java -version >/dev/null 2>&1; then
  export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
  export PATH="$JAVA_HOME/bin:$PATH"
fi

# --- version ---------------------------------------------------------------
current=$(sed -n 's/^version: *//p' pubspec.yaml)
name=${current%%+*}
build=${current##*+}
if [[ $bump == 1 ]]; then
  build=$((build + 1))
  sed -i '' "s/^version: .*/version: $name+$build/" pubspec.yaml
fi
version="$name+$build"
echo "==> Version $version"

# --- test ------------------------------------------------------------------
echo "==> Tests"
command -v stockfish >/dev/null || echo "   (no stockfish on PATH: the engine tests will be skipped)"
flutter analyze
flutter test

# --- build -----------------------------------------------------------------
echo "==> Building"
out=build/app/outputs/flutter-apk
rm -f "$out"/*.apk "$out"/*.sha1   # no stale APKs to grab by mistake
CHESS_SIGN_WITH_DEBUG_KEY=1 CHESS_COMPRESS_NATIVE_LIBS=1 \
  flutter build apk --release --split-per-abi --target-platform android-arm64

src="$out/app-arm64-v8a-release.apk"
mkdir -p dist
dest="dist/knightly-$version.apk"
cp "$src" "$dest"
ln -sf "$(basename "$dest")" dist/knightly-latest.apk

# --- verify ----------------------------------------------------------------
badging=$("$(tool aapt2)" dump badging "$dest")
code=$(sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p" <<<"$badging")
vname=$(sed -n "s/.*versionName='\([^']*\)'.*/\1/p" <<<"$badging")
grep -q "native-code:.*'arm64-v8a'" <<<"$badging" || { echo "!! no arm64-v8a code in the APK" >&2; exit 1; }
last=$(cat dist/.last-version-code 2>/dev/null || echo 0)
if [[ $bump == 1 ]] && (( code <= last )); then
  echo "!! versionCode $code is not above the last build ($last); the phone will refuse it." >&2
  exit 1
fi

cert=$("$(tool apksigner)" verify --print-certs "$dest" 2>/dev/null | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)
[[ -n $cert ]] || { echo "!! the APK is not signed" >&2; exit 1; }
if [[ -f android/signing-cert.sha256 ]]; then
  expected=$(cat android/signing-cert.sha256)
  if [[ $cert != "$expected" ]]; then
    echo "!! Signed with a different key than every earlier build:" >&2
    echo "     this APK   $cert" >&2
    echo "     expected   $expected" >&2
    echo "   It will NOT install over the copy on the phone. Build on the machine" >&2
    echo "   that holds the usual keystore. (If the key really is meant to change," >&2
    echo "   delete android/signing-cert.sha256 and uninstall the app once.)" >&2
    exit 1
  fi
else
  echo "$cert" > android/signing-cert.sha256
fi

size=$(stat -f %z "$dest")
if (( size > 30 * 1024 * 1024 )); then
  echo "!! $dest is $((size / 1048576)) MiB, over the 30 MiB attachment limit." >&2
  exit 1
fi
echo "$code" > dist/.last-version-code
echo "==> $dest  (versionName $vname, versionCode $code, $((size / 1048576)) MiB, key ${cert:0:16})"

# --- install ---------------------------------------------------------------
if [[ $install == 1 ]]; then
  echo "==> Installing"
  "$sdk/platform-tools/adb" install -r "$dest"
fi
