#!/usr/bin/env bash
# Builds one beta locally. This script never pushes or publishes a release.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${APP_KEYSTORE:?Set APP_KEYSTORE to an absolute path outside this repository}"
: "${APP_KEY_PASSWORD:?Read the keystore password into APP_KEY_PASSWORD}"
[[ "$APP_KEYSTORE" = /* && -f "$APP_KEYSTORE" ]] || { echo "Missing keystore" >&2; exit 1; }
for tool in java javac keytool apksigner aapt sha256sum; do
  command -v "$tool" >/dev/null || { echo "Missing $tool (JDK or Android Build Tools)" >&2; exit 1; }
done
value=$(awk '/^version:/{print $2; exit}' pubspec.yaml)
[[ "$value" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[0-9]+\+[1-9][0-9]*$ ]] || { echo "Expected a beta version with a new build number" >&2; exit 1; }
tag="v${value%+*}"
build="${value#*+}"
name=$(awk '/^name:/{print $2; exit}' pubspec.yaml | tr '_' '-')
apk="$name-$tag.apk"
expected=$(keytool -exportcert -alias "${APP_KEY_ALIAS:-beta}" -keystore "$APP_KEYSTORE" -storepass:env APP_KEY_PASSWORD | sha256sum | cut -d' ' -f1)
bash tool/check.sh
flutter build apk --release --no-pub --build-name="${tag#v}" --build-number="$build"
file=build/app/outputs/flutter-apk/app-release.apk
cert=$(apksigner verify --print-certs "$file")
actual=$(printf '%s\n' "$cert" | awk '/Signer #1 certificate SHA-256 digest:/ {print $NF}')
[[ "$expected" == "$actual" ]] || { echo "Unexpected signing certificate" >&2; exit 1; }
info=$(aapt dump badging "$file")
[[ "$info" == *"versionCode='$build'"* && "$info" == *"versionName='${tag#v}'"* ]] || { echo "Version mismatch" >&2; exit 1; }
mkdir -p artifacts
cp "$file" "artifacts/$apk"
(cd artifacts && sha256sum "$apk" > "$apk.sha256" && sha256sum --check "$apk.sha256")
printf 'Certificate SHA-256 %s\nAPK artifacts/%s\n' "$actual" "$apk"
