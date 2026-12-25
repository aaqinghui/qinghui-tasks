#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
用法：package-flutter.sh [选项]

从当前 Flutter 仓库 HEAD 构建 Android release APK 和 HarmonyOS release HAP，
复用本机已有签名材料完成验签，并输出 SHA-256。

选项：
  --android-only       只构建 Android APK
  --harmony-only       只构建 HarmonyOS HAP
  --output DIR         指定产物目录
  --allow-dirty        允许工作区有未提交改动
  -h, --help           显示帮助

常用环境变量：
  QH_REPO                     Flutter 仓库，默认本脚本所在仓库
  QH_ARTIFACT_ROOT            产物根目录，默认 ~/install/qinghui-delivery
  QH_FLUTTER                  官方 Flutter，默认 ~/install/flutter/bin/flutter
  QH_FLUTTER_OHOS             CPF Flutter，默认 ~/install/flutter-ohos/bin/flutter
  QH_OHOS_TOOLS               鸿蒙 Command Line Tools，默认 ~/install/command-line-tools
  ANDROID_HOME                Android SDK，默认 ~/install/android/sdk
  QH_ANDROID_JAVA_HOME        Android JDK，默认 openjdk@21（Gradle 9.5 lint 需要）
  QH_HARMONY_JAVA_HOME        HarmonyOS JDK，默认 openjdk@21
  QH_ANDROID_KEYSTORE_PATH    默认 ~/.qinghui-signing/android/release/qinghui-release.jks
  QH_ANDROID_KEY_ALIAS        默认 qinghui-release
  QH_ANDROID_KEYSTORE_PASSWORD_FILE 默认 keystore 同目录 password.txt
  QH_HARMONY_SIGNING_DIR      默认 ~/install/harmonyos/qinghui-device-signing
  QH_HARMONY_CERT             默认 ~/install/harmonyos/1.cer
  QH_HARMONY_PROFILE          默认 ~/install/harmonyos/1Debug.p7b

打包前会先运行 scripts/fetch-agent-runtime.sh 构建助手运行包；若其生成物与源码不一致，
工作区会变脏并中止，提交后重跑。

签名材料不写入仓库；脚本只打包，不安装、不启动设备。
EOF
}

die() {
  printf '错误：%s\n' "$*" >&2
  exit 1
}

info() {
  printf '\n==> %s\n' "$*"
}

script_dir=$(cd "$(dirname "$0")" && pwd)
ORIGINAL_PWD=$PWD
QH_REPO=${QH_REPO:-$(cd "$script_dir/.." && pwd)}
QH_ARTIFACT_ROOT=${QH_ARTIFACT_ROOT:-$HOME/install/qinghui-delivery}
QH_FLUTTER=${QH_FLUTTER:-$HOME/install/flutter/bin/flutter}
QH_FLUTTER_OHOS=${QH_FLUTTER_OHOS:-$HOME/install/flutter-ohos/bin/flutter}
QH_OHOS_TOOLS=${QH_OHOS_TOOLS:-$HOME/install/command-line-tools}
ANDROID_HOME=${ANDROID_HOME:-$HOME/install/android/sdk}
QH_ANDROID_JAVA_HOME=${QH_ANDROID_JAVA_HOME:-/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home}
QH_HARMONY_JAVA_HOME=${QH_HARMONY_JAVA_HOME:-/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home}
QH_DEVECO_HOME=$QH_OHOS_TOOLS
DEVECO_SDK_HOME=${DEVECO_SDK_HOME:-$QH_DEVECO_HOME/sdk}

QH_ANDROID_KEYSTORE_PATH=${QH_ANDROID_KEYSTORE_PATH:-$HOME/.qinghui-signing/android/release/qinghui-release.jks}
QH_ANDROID_KEY_ALIAS=${QH_ANDROID_KEY_ALIAS:-qinghui-release}
QH_ANDROID_KEYSTORE_PASSWORD_FILE=${QH_ANDROID_KEYSTORE_PASSWORD_FILE:-$(dirname "$QH_ANDROID_KEYSTORE_PATH")/password.txt}
QH_ANDROID_KEY_PASSWORD=${QH_ANDROID_KEY_PASSWORD:-}
QH_HARMONY_SIGNING_DIR=${QH_HARMONY_SIGNING_DIR:-$HOME/install/harmonyos/qinghui-device-signing}
QH_HARMONY_KEYSTORE=${QH_HARMONY_KEYSTORE:-$QH_HARMONY_SIGNING_DIR/qinghui-debug.p12}
QH_HARMONY_CERT=${QH_HARMONY_CERT:-$HOME/install/harmonyos/1.cer}
QH_HARMONY_PROFILE=${QH_HARMONY_PROFILE:-$HOME/install/harmonyos/1Debug.p7b}
QH_HARMONY_KEY_ALIAS=${QH_HARMONY_KEY_ALIAS:-qinghui-device-debug}
QH_HARMONY_KEYCHAIN_SERVICE=${QH_HARMONY_KEYCHAIN_SERVICE:-com.qinghui.tasks.harmony.device-debug}
QH_HARMONY_KEYCHAIN_ACCOUNT=${QH_HARMONY_KEYCHAIN_ACCOUNT:-qinghui-device-debug}

build_android=1
build_harmony=1
allow_dirty=${QH_ALLOW_DIRTY:-0}
output_dir=

while (( $# > 0 )); do
  case "$1" in
    --android-only)
      build_android=1
      build_harmony=0
      ;;
    --harmony-only)
      build_android=0
      build_harmony=1
      ;;
    --output)
      (( $# >= 2 )) || die '--output 后需要目录'
      output_dir=$2
      shift
      ;;
    --allow-dirty)
      allow_dirty=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "未知参数：$1"
      ;;
  esac
  shift
done

command -v git >/dev/null || die '找不到 git'
command -v python3 >/dev/null || die '找不到 python3'
[[ -e "$QH_REPO/.git" ]] || die "不是 git 仓库：${QH_REPO}"
cd "$QH_REPO"

info '构建 Agent 运行包'
command -v npm >/dev/null 2>&1 || die '找不到 npm（构建 Agent 运行包需要 Node.js/npm）'
"$script_dir/fetch-agent-runtime.sh"

if [[ -n "$(git status --porcelain)" && "$allow_dirty" != 1 ]]; then
  git status --short
  die 'Flutter 仓库工作区不干净（若 assets/agent/index.html 刚被重新构建，请提交后重跑）。提交改动后重跑，或显式设置 QH_ALLOW_DIRTY=1。'
fi

commit=$(git rev-parse --short=8 HEAD)
commit_full=$(git rev-parse HEAD)
date_tag=$(TZ=Asia/Shanghai date +%F)
[[ -n "$output_dir" ]] || output_dir="$QH_ARTIFACT_ROOT/$date_tag-$commit"
if [[ "$output_dir" != /* ]]; then
  output_dir="$ORIGINAL_PWD/$output_dir"
fi
mkdir -p "$output_dir"

pub_version=$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml | head -1)
[[ "$pub_version" == *+* ]] || die "pubspec.yaml 缺少 build number：${pub_version}"
version_name=${pub_version%%+*}
android_code=${pub_version##*+}
read -r harmony_version harmony_code <<<"$(
  python3 - ohos/AppScope/app.json5 <<'PY'
import re
import sys
from pathlib import Path
text = Path(sys.argv[1]).read_text(encoding="utf-8")
version_name = re.search(r'"versionName"\s*:\s*"([^"]+)"', text)
version_code = re.search(r'"versionCode"\s*:\s*(\d+)', text)
if not version_name or not version_code:
    raise SystemExit("无法读取 HarmonyOS 版本")
print(version_name.group(1), version_code.group(1))
PY
)"
if [[ "$version_name" != "$harmony_version" ]]; then
  die "Android 版本名 ${version_name} 与 HarmonyOS 版本名 ${harmony_version} 不一致"
fi

printf '仓库：%s\n提交：%s\n产物目录：%s\n' "$QH_REPO" "$commit_full" "$output_dir"

backup_dir=$(mktemp -d)
android_key_properties="$QH_REPO/android/key.properties"
had_android_key=0
if [[ -f "$android_key_properties" ]]; then
  had_android_key=1
  cp "$android_key_properties" "$backup_dir/key.properties"
fi
cp pubspec.lock "$backup_dir/pubspec.lock"
for path in \
  .flutter-plugins \
  .flutter-plugins-dependencies \
  .dart_tool/package_config.json \
  .dart_tool/package_graph.json \
  .dart_tool/package_config_subset \
  .dart_tool/version \
  .dart_tool/native_assets.yaml; do
  if [[ -f "$path" ]]; then
    mkdir -p "$backup_dir/$(dirname "$path")"
    cp "$path" "$backup_dir/$path"
  fi
done

cleanup() {
  if [[ "$had_android_key" == 1 ]]; then
    cp "$backup_dir/key.properties" "$android_key_properties"
  else
    rm -f "$android_key_properties"
  fi
  cp "$backup_dir/pubspec.lock" pubspec.lock
  for path in \
    .flutter-plugins \
    .flutter-plugins-dependencies \
    .dart_tool/package_config.json \
    .dart_tool/package_graph.json \
    .dart_tool/package_config_subset \
    .dart_tool/version \
    .dart_tool/native_assets.yaml; do
    if [[ -f "$backup_dir/$path" ]]; then
      cp "$backup_dir/$path" "$path"
    else
      rm -f "$path"
    fi
  done
  rm -rf "$backup_dir"
  rm -f "$QH_REPO/flutter_01.log"
}
trap cleanup EXIT INT TERM

android_path=
android_hash=
harmony_path=
harmony_hash=

if (( build_android == 1 )); then
  info '构建 Android release'
  command -v "$QH_ANDROID_JAVA_HOME/bin/java" >/dev/null 2>&1 ||
    die "找不到 Android JDK：${QH_ANDROID_JAVA_HOME}"
  [[ -x "$QH_FLUTTER" ]] || die "找不到 Flutter：${QH_FLUTTER}"
  [[ -f "$QH_ANDROID_KEYSTORE_PATH" ]] || die "找不到 Android 签名 keystore：${QH_ANDROID_KEYSTORE_PATH}"
  [[ -f "$QH_ANDROID_KEYSTORE_PASSWORD_FILE" ]] ||
    die "找不到 Android keystore 密码文件：${QH_ANDROID_KEYSTORE_PASSWORD_FILE}"

  python3 - "$android_key_properties" "$QH_ANDROID_KEYSTORE_PATH" "$QH_ANDROID_KEY_ALIAS" "$QH_ANDROID_KEYSTORE_PASSWORD_FILE" "$QH_ANDROID_KEY_PASSWORD" <<'PY'
import sys
from pathlib import Path

def escape(value):
    return value.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "")

key_file = Path(sys.argv[1])
store_file = sys.argv[2]
key_alias = sys.argv[3]
store_password = Path(sys.argv[4]).read_text(encoding="utf-8").strip()
key_password = sys.argv[5] or store_password
if not store_password:
    raise SystemExit("Android keystore 密码为空")
key_file.write_text(
    "\n".join(
        [
            f"storePassword={escape(store_password)}",
            f"keyPassword={escape(key_password)}",
            f"keyAlias={escape(key_alias)}",
            f"storeFile={escape(store_file)}",
        ]
    )
    + "\n",
    encoding="utf-8",
)
PY

  JAVA_HOME="$QH_ANDROID_JAVA_HOME" \
  ANDROID_HOME="$ANDROID_HOME" \
  PUB_HOSTED_URL="https://pub.dev" \
    "$QH_FLUTTER" build apk --release --no-pub \
    --build-name "$version_name" --build-number "$android_code"

  apk_source="$QH_REPO/build/app/outputs/flutter-apk/app-release.apk"
  [[ -f "$apk_source" ]] || die "找不到 Android APK：${apk_source}"

  aapt2=$(find "$ANDROID_HOME/build-tools" -type f -name aapt2 2>/dev/null | sort -V | tail -1)
  apksigner=$(find "$ANDROID_HOME/build-tools" -type f -name apksigner 2>/dev/null | sort -V | tail -1)
  [[ -n "$aapt2" ]] || die '找不到 Android aapt2'
  [[ -n "$apksigner" ]] || die '找不到 Android apksigner'

  package_line=$("$aapt2" dump badging "$apk_source" | sed -n "/^package: /p" | head -1)
  [[ "$package_line" == *"name='com.qinghui.tasks'"* ]] ||
    die "Android 包名不正确：${package_line}"
  [[ "$package_line" == *"versionCode='${android_code}'"* ]] ||
    die "Android versionCode 不正确：${package_line}"
  [[ "$package_line" == *"versionName='${version_name}'"* ]] ||
    die "Android versionName 不正确：${package_line}"
  "$apksigner" verify "$apk_source" >/dev/null ||
    die 'Android APK 签名验证失败'

  apk_name="qinghui-android-${version_name}-${android_code}-${commit}.apk"
  apk_target="$output_dir/$apk_name"
  cp -p "$apk_source" "$apk_target"
  android_hash=$(shasum -a 256 "$apk_target" | awk '{print $1}')
  printf '%s  %s\n' "$android_hash" "$apk_name" >"$apk_target.sha256"
  android_path=$apk_target
  printf 'Android：%s（%s）\n' "$apk_target" "$android_hash"
fi

if (( build_harmony == 1 )); then
  info '构建 HarmonyOS release HAP'
  command -v "$QH_HARMONY_JAVA_HOME/bin/java" >/dev/null 2>&1 ||
    die "找不到 HarmonyOS JDK：${QH_HARMONY_JAVA_HOME}"
  [[ -x "$QH_FLUTTER_OHOS" ]] || die "找不到 CPF Flutter：${QH_FLUTTER_OHOS}"
  [[ -x "$QH_DEVECO_HOME/bin/hvigorw" ]] ||
    die "找不到 hvigorw：${QH_DEVECO_HOME}/bin/hvigorw"
  [[ -f "$DEVECO_SDK_HOME/default/openharmony/toolchains/lib/hap-sign-tool.jar" ]] ||
    die "找不到 hap-sign-tool.jar：${DEVECO_SDK_HOME}"
  [[ -f "$QH_HARMONY_KEYSTORE" ]] || die "找不到 HarmonyOS 私钥：${QH_HARMONY_KEYSTORE}"
  [[ -f "$QH_HARMONY_CERT" ]] || die "找不到 HarmonyOS 证书：${QH_HARMONY_CERT}"
  [[ -f "$QH_HARMONY_PROFILE" ]] || die "找不到 HarmonyOS Profile：${QH_HARMONY_PROFILE}"
  command -v security >/dev/null || die '找不到 macOS security 命令'
  [[ -f pubspec.lock.ohos ]] || die '缺少 pubspec.lock.ohos'

  cp pubspec.lock.ohos pubspec.lock
  rm -f "$QH_REPO/build/ohos/hap/"*.hap
  export JAVA_HOME="$QH_HARMONY_JAVA_HOME"
  export DEVECO_SDK_HOME
  export PUB_HOSTED_URL="https://pub.dev"
  export PATH="$QH_HARMONY_JAVA_HOME/bin:$QH_DEVECO_HOME/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"
  "$QH_FLUTTER_OHOS" pub get --enforce-lockfile
  "$QH_FLUTTER_OHOS" build hap --release --no-codesign --no-pub \
    --build-name "$version_name" --build-number "$harmony_code"

  hap_source=$(find "$QH_REPO/build/ohos" -type f -name '*.hap' 2>/dev/null | head -1)
  [[ -n "$hap_source" && -f "$hap_source" ]] || die '找不到 HarmonyOS HAP 产物'

  harmony_result=$(
    QH_HAP_SOURCE="$hap_source" \
    QH_HAP_OUTPUT_DIR="$output_dir" \
    QH_COMMIT="$commit" \
    QH_JAVA="$QH_HARMONY_JAVA_HOME/bin/java" \
    QH_SIGN_TOOL="$DEVECO_SDK_HOME/default/openharmony/toolchains/lib/hap-sign-tool.jar" \
    QH_KEYSTORE="$QH_HARMONY_KEYSTORE" \
    QH_CERT="$QH_HARMONY_CERT" \
    QH_PROFILE="$QH_HARMONY_PROFILE" \
    QH_KEY_ALIAS="$QH_HARMONY_KEY_ALIAS" \
    QH_KEYCHAIN_SERVICE="$QH_HARMONY_KEYCHAIN_SERVICE" \
    QH_KEYCHAIN_ACCOUNT="$QH_HARMONY_KEYCHAIN_ACCOUNT" \
    python3 - <<'PY'
import hashlib
import json
import os
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZipFile

source = Path(os.environ["QH_HAP_SOURCE"])
out_dir = Path(os.environ["QH_HAP_OUTPUT_DIR"])
commit = os.environ["QH_COMMIT"]
java = Path(os.environ["QH_JAVA"])
jar = Path(os.environ["QH_SIGN_TOOL"])
key = Path(os.environ["QH_KEYSTORE"])
cert = Path(os.environ["QH_CERT"])
profile = Path(os.environ["QH_PROFILE"])
alias = os.environ["QH_KEY_ALIAS"]
service = os.environ["QH_KEYCHAIN_SERVICE"]
account = os.environ["QH_KEYCHAIN_ACCOUNT"]

with ZipFile(source) as archive:
    app = json.loads(archive.read("module.json"))["app"]
if app["bundleName"] != "com.qinghui.tasks":
    raise SystemExit(f'Unexpected bundle: {app["bundleName"]}')
version_name = app["versionName"]
version_code = app["versionCode"]
output = out_dir / f"qinghui-harmony-{version_name}-{version_code}-{commit}.hap"

password = subprocess.run(
    ["security", "find-generic-password", "-a", account, "-s", service, "-w"],
    check=True,
    capture_output=True,
    text=True,
).stdout.rstrip("\r\n")
if not password:
    raise SystemExit("HarmonyOS signing password not found in Keychain")

with tempfile.TemporaryDirectory(prefix=".qinghui-sign-", dir=out_dir) as temp_dir:
    temp = Path(temp_dir)
    args_file = temp / "args"
    verify_chain = temp / "verified.cer"
    verify_profile = temp / "verified.p7b"
    candidate = temp / "candidate.hap"

    def run_tool(arguments):
        values = ["-jar", str(jar), *arguments]
        args_file.write_text(
            "\n".join(
                '"' + str(value).replace("\\", "\\\\").replace('"', '\\"') + '"'
                for value in values
            )
            + "\n",
            encoding="utf-8",
        )
        args_file.chmod(0o600)
        result = subprocess.run(
            [str(java), f"@{args_file}"],
            capture_output=True,
            text=True,
            timeout=120,
        )
        if result.returncode:
            details = []
            for line in (result.stdout + result.stderr).splitlines():
                line = line.replace(password, "<redacted>")
                if any(
                    word in line.lower()
                    for word in ("error", "fail", "warn", "exception", "succeed", "success")
                ):
                    details.append(line)
            raise SystemExit(
                "\n".join(details[-12:])
                or f"hap-sign-tool failed with status {result.returncode}"
            )

    run_tool(
        [
            "sign-app",
            "-mode",
            "localSign",
            "-keyAlias",
            alias,
            "-keyPwd",
            password,
            "-keystoreFile",
            str(key),
            "-keystorePwd",
            password,
            "-appCertFile",
            str(cert),
            "-profileFile",
            str(profile),
            "-profileSigned",
            "1",
            "-signAlg",
            "SHA256withECDSA",
            "-compatibleVersion",
            "26",
            "-signCode",
            "1",
            "-inFile",
            str(source),
            "-outFile",
            str(candidate),
        ]
    )
    run_tool(
        [
            "verify-app",
            "-inFile",
            str(candidate),
            "-outCertChain",
            str(verify_chain),
            "-outProfile",
            str(verify_profile),
        ]
    )
    if verify_profile.read_bytes() != profile.read_bytes():
        raise SystemExit("Embedded profile differs from the selected test-device profile")

    with ZipFile(candidate) as signed_zip, ZipFile(source) as source_zip:
        if signed_zip.testzip():
            raise SystemExit("Signed HAP ZIP integrity check failed")
        for name in ("module.json", "ets/modules.abc"):
            if hashlib.sha256(signed_zip.read(name)).digest() != hashlib.sha256(
                source_zip.read(name)
            ).digest():
                raise SystemExit(f"{name} changed unexpectedly while signing")

    os.replace(candidate, output)

digest = hashlib.sha256(output.read_bytes()).hexdigest()
(output.parent / f"{output.name}.sha256").write_text(
    f"{digest}  {output.name}\n", encoding="utf-8"
)
print(f"{version_name}\t{version_code}\t{digest}\t{output}")
PY
  )

  IFS=$'\t' read -r harmony_version_out harmony_code_out harmony_hash harmony_path <<<"$harmony_result"
  [[ -n "$harmony_path" && -f "$harmony_path" ]] || die 'HarmonyOS 签名产物未生成'
  printf 'HarmonyOS：%s（%s）\n' "$harmony_path" "$harmony_hash"
fi

info '打包完成'
if [[ -n "$android_path" ]]; then
  printf 'Android APK：%s\nSHA-256：%s\n' "$android_path" "$android_hash"
fi
if [[ -n "$harmony_path" ]]; then
  printf 'HarmonyOS HAP：%s\nSHA-256：%s\n' "$harmony_path" "$harmony_hash"
  printf '\n鸿蒙安装：\n  HDC_BIN="%s/default/openharmony/toolchains/hdc" \\\n' "$DEVECO_SDK_HOME"
  printf '    "%s/harmony/scripts/install-device-hap.sh" "%s"\n' "$HOME/code/qinghui-tasks" "$harmony_path"
fi
