#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
sdk=${ANDROID_HOME:?Set ANDROID_HOME to the Android SDK}
java=${JAVA_HOME:?Set JAVA_HOME to JDK 17}
tools="$sdk/build-tools/35.0.1"
platform="$sdk/platforms/android-35/android.jar"
output=${1:?Specify the APK output path}
: "${APK_KEYSTORE:?Set APK_KEYSTORE to the release signing keystore}"
: "${APK_STORE_PASS:?Set APK_STORE_PASS to the keystore password}"

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/res/drawable-nodpi" "$stage/res/values" "$stage/classes" "$stage/dex"
cp "$repo/server/public/icon-192.png" "$stage/res/drawable-nodpi/launcher.png"
cat > "$stage/res/values/strings.xml" <<'XML'
<resources>
    <string name="asset_statements" translatable="false">[{&quot;relation&quot;:[&quot;delegate_permission/common.handle_all_urls&quot;],&quot;target&quot;:{&quot;namespace&quot;:&quot;web&quot;,&quot;site&quot;:&quot;https://pokemon.tagai.fun&quot;}}]</string>
</resources>
XML
maven=https://dl.google.com/dl/android/maven2/androidx
curl -fsSL --retry 2 "$maven/browser/browser/1.8.0/browser-1.8.0.aar" -o "$stage/browser.aar"
curl -fsSL --retry 2 "$maven/core/core/1.13.1/core-1.13.1.aar" -o "$stage/core.aar"
for lib in browser core; do
    unzip -p "$stage/$lib.aar" classes.jar > "$stage/$lib.jar"
done
export PATH="$java/bin:$PATH"
"$tools/aapt2" compile --dir "$stage/res" -o "$stage/resources.zip"
"$tools/aapt2" link -I "$platform" --manifest "$here/AndroidManifest.xml" \
    "$stage/resources.zip" -o "$stage/unsigned.apk"
"$java/bin/javac" --release 8 -classpath "$platform:$stage/browser.jar:$stage/core.jar" \
    -d "$stage/classes" "$here/src/com/aipro/firered/LauncherActivity.java"
jar cf "$stage/app.jar" -C "$stage/classes" .
"$tools/d8" --release --min-api 24 --lib "$platform" --output "$stage/dex" \
    "$stage/app.jar" "$stage/browser.jar" "$stage/core.jar"
(cd "$stage/dex" && zip -q -0 "$stage/unsigned.apk" classes*.dex)
"$tools/zipalign" -f 4 "$stage/unsigned.apk" "$stage/aligned.apk"
"$tools/apksigner" sign --ks "$APK_KEYSTORE" --ks-key-alias firered --ks-pass env:APK_STORE_PASS \
    --v4-signing-enabled false --out "$output" "$stage/aligned.apk"
"$tools/apksigner" verify --print-certs "$output"
