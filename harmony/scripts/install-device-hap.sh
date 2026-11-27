#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '用法：install-device-hap.sh <已为真机签名的清辉 HAP> [USB 设备号]' \
    '仅有一台已连接的 USB 设备时，可省略设备号。HDC_BIN 可指定 hdc 路径。'
}

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
  usage
  exit 0
fi
if (( $# < 1 || $# > 2 )); then
  usage >&2
  exit 2
fi

hap=$1
[[ $hap == /* ]] || hap=$PWD/$hap
[[ $hap == *.hap && -f $hap && -r $hap ]] || fail "找不到可读的 HAP：$hap"

hdc=${HDC_BIN:-}
if [[ -z $hdc ]]; then
  sdk=${DEVECO_SDK_HOME:-$HOME/install/command-line-tools/sdk}
  hdc=$sdk/default/openharmony/toolchains/hdc
  [[ -x $hdc ]] || hdc=hdc
fi
command -v "$hdc" >/dev/null || fail '找不到 hdc。请设置 HDC_BIN 或安装鸿蒙 Command Line Tools。'
command -v python3 >/dev/null || fail '需要 python3 读取 HAP 的包名和版本。'

version=$(python3 - "$hap" <<'PY'
import json
import sys
from zipfile import BadZipFile, ZipFile

try:
    with ZipFile(sys.argv[1]) as archive:
        app = json.loads(archive.read("module.json"))["app"]
    if app["bundleName"] != "com.qinghui.tasks":
        sys.exit("请选择包名为 com.qinghui.tasks 的清辉 HAP。")
    print(f"{app['versionName']}（{app['versionCode']}）")
except (BadZipFile, OSError, ValueError, KeyError, TypeError):
    sys.exit("无法读取 HAP 的包名和版本。")
PY
)

listing=$("$hdc" list targets -v) || fail '无法获取 HDC 设备列表。'
[[ $listing != *'Connect server failed'* ]] || fail '无法连接 HDC 服务。'
usb_targets=$(printf '%s\n' "$listing" | awk '$2 == "USB" && $3 == "Connected" {print $1}')
[[ -n $usb_targets ]] || fail '没有已连接的 USB 手机。请解锁手机，打开 USB 调试并允许这台 Mac 调试。'

target=${2:-}
if [[ -n $target ]]; then
  printf '%s\n' "$usb_targets" | grep -Fxq -- "$target" || fail '指定设备不在已连接的 USB 手机列表中。'
elif [[ $usb_targets == *$'\n'* ]]; then
  printf '有多台 USB 设备，请在 HAP 后指定设备号：\n%s\n' "$usb_targets" >&2
  exit 2
else
  target=$usb_targets
fi

printf '正在覆盖安装清辉清单 %s …\n' "$version"
output=$("$hdc" -t "$target" install -r "$hap" 2>&1) || {
  printf '%s\n' "$output" >&2
  fail 'HDC 覆盖安装失败。'
}
printf '%s\n' "$output"
[[ $output == *'install bundle successfully'* ]] || fail 'HDC 未确认安装成功。请查看上方原因。'
printf '清辉清单 %s 已覆盖安装。\n' "$version"
