#!/usr/bin/env bash
# Builds a debug APK. Usage: GODOT=/path/to/godot tools/build_apk.sh [output.apk]
# Needs: the pinned Godot with matching export templates, Java 17+, apksigner and adb.
# The debug keystore is generated locally and never committed.
set -euo pipefail
# Resolve the output before changing folder: Godot reads relative paths from the project folder.
OUT="${1:+$(realpath -m "$1")}"
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT="${OUT:-$PWD/build/fourfold-debug.apk}"
WORK="$PWD/build"
SDK="${ANDROID_HOME:-$WORK/android-sdk}"
mkdir -p "$WORK" "$(dirname "$OUT")"

if [ -z "${ANDROID_HOME:-}" ]; then
  # This export repackages Godot's prebuilt APK template, so nothing is compiled.
  # Godot 4.8 still checks that these exact folders exist. Only apksigner and adb are real;
  # the platform and cmdline-tools folders are empty stand-ins, not SDK packages.
  # Set ANDROID_HOME to use a full SDK instead.
  mkdir -p "$SDK/build-tools/36.1.0" "$SDK/platform-tools" "$SDK/platforms/android-36" "$SDK/cmdline-tools/latest"
  ln -sf "$(command -v apksigner)" "$SDK/build-tools/36.1.0/apksigner"
  ln -sf "$(command -v adb)" "$SDK/platform-tools/adb"
fi

KEY="$WORK/debug.keystore"
if [ ! -f "$KEY" ]; then
  keytool -genkeypair -keystore "$KEY" -storepass android -keypass android -alias androiddebugkey \
    -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 10000 >/dev/null 2>&1
fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEY" GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android

JAVA="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v javac || command -v java)")")")}"
CONF="$WORK/godot-config"
mkdir -p "$CONF/godot"
VER="$("$GODOT" --headless --version | cut -d. -f1,2)"
cat > "$CONF/godot/editor_settings-$VER.tres" <<CFG
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$SDK"
export/android/java_sdk_path = "$JAVA"
export/android/debug_keystore = "$KEY"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
CFG
rm -f "$OUT"
XDG_CONFIG_HOME="$CONF" "$GODOT" --headless --path game --export-debug Android "$OUT"
test -s "$OUT"
apksigner verify --print-certs "$OUT" | head -3
