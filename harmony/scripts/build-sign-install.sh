#!/usr/bin/env bash
set -euo pipefail

: "${JAVA_HOME:?请先设置 JAVA_HOME 为 JDK 21}"
: "${DEVECO_SDK_HOME:?请先设置 DEVECO_SDK_HOME}"

HARMONY_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TOOLCHAIN_LIB="$DEVECO_SDK_HOME/default/openharmony/toolchains/lib"
SIGN_DIR="$HARMONY_DIR/build/debug-signing"
TARGET="${QH_HDC_TARGET:-127.0.0.1:5555}"
COMPATIBLE_API="${QH_COMPATIBLE_API:-26}"
HDC="${HDC_BIN:-$DEVECO_SDK_HOME/default/openharmony/toolchains/hdc}"

if [[ ! -x "$HDC" ]]; then
  HDC="$(command -v hdc)"
fi

mkdir -p "$SIGN_DIR"
cd "$HARMONY_DIR"

node scripts/generate-icons.mjs
node scripts/check-gallery.mjs
hvigorw --mode module \
  -p product=default \
  -p module=entry@default \
  -p buildMode=debug \
  assembleHap --no-daemon

UDID="$("$HDC" -t "$TARGET" shell bm get -u | awk '/^[0-9A-F]+$/{print; exit}')"
if [[ -z "$UDID" ]]; then
  echo "无法从 $TARGET 获取模拟器 UDID" >&2
  exit 1
fi

jq \
  --arg bundle "com.qinghui.tasks" \
  --arg udid "$UDID" \
  '.validity["not-before"]=1763337600
   | .validity["not-after"]=1893456000
   | .["bundle-info"]["bundle-name"]=$bundle
   | .["debug-info"]["device-ids"]=[$udid]' \
  "$TOOLCHAIN_LIB/UnsgnedDebugProfileTemplate.json" > "$SIGN_DIR/profile.json"

jq -r '.["bundle-info"]["development-certificate"]' \
  "$SIGN_DIR/profile.json" > "$SIGN_DIR/app-release.cer"
"$JAVA_HOME/bin/keytool" -exportcert -rfc \
  -alias "openharmony application ca" \
  -keystore "$TOOLCHAIN_LIB/OpenHarmony.p12" \
  -storepass 123456 > "$SIGN_DIR/app-ca.pem"
"$JAVA_HOME/bin/keytool" -exportcert -rfc \
  -alias "openharmony application root ca" \
  -keystore "$TOOLCHAIN_LIB/OpenHarmony.p12" \
  -storepass 123456 > "$SIGN_DIR/app-root.pem"
cat "$SIGN_DIR/app-release.cer" "$SIGN_DIR/app-ca.pem" "$SIGN_DIR/app-root.pem" \
  > "$SIGN_DIR/app-release-chain.pem"

"$JAVA_HOME/bin/java" -jar "$TOOLCHAIN_LIB/hap-sign-tool.jar" sign-profile \
  -mode localSign \
  -keyAlias "openharmony application profile debug" \
  -keyPwd 123456 \
  -profileCertFile "$TOOLCHAIN_LIB/OpenHarmonyProfileDebug.pem" \
  -inFile "$SIGN_DIR/profile.json" \
  -signAlg SHA256withECDSA \
  -keystoreFile "$TOOLCHAIN_LIB/OpenHarmony.p12" \
  -keystorePwd 123456 \
  -outFile "$SIGN_DIR/profile.p7b"

"$JAVA_HOME/bin/java" -jar "$TOOLCHAIN_LIB/hap-sign-tool.jar" sign-app \
  -mode localSign \
  -keyAlias "openharmony application release" \
  -keyPwd 123456 \
  -appCertFile "$SIGN_DIR/app-release-chain.pem" \
  -profileFile "$SIGN_DIR/profile.p7b" \
  -inFile "entry/build/default/outputs/default/entry-default-unsigned.hap" \
  -signAlg SHA256withECDSA \
  -keystoreFile "$TOOLCHAIN_LIB/OpenHarmony.p12" \
  -keystorePwd 123456 \
  -outFile "$SIGN_DIR/entry-default-signed.hap" \
  -compatibleVersion "$COMPATIBLE_API" \
  -signCode 1

"$JAVA_HOME/bin/java" -jar "$TOOLCHAIN_LIB/hap-sign-tool.jar" verify-app \
  -inFile "$SIGN_DIR/entry-default-signed.hap" \
  -outCertChain "$SIGN_DIR/verify-cert.cer" \
  -outProfile "$SIGN_DIR/verify-profile.p7b"

"$HDC" -t "$TARGET" install -r "$SIGN_DIR/entry-default-signed.hap"
"$HDC" -t "$TARGET" shell aa start -a EntryAbility -b com.qinghui.tasks

echo "已安装：$SIGN_DIR/entry-default-signed.hap"
