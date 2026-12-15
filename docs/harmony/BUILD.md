# 清辉清单 HarmonyOS 构建与签名

## 首次配置

使用 JDK 21 和与项目兼容的 HarmonyOS SDK。已有工具链可直接到第 1 节。Android 仍用 JDK 17。SDK、密钥和 Profile 留在仓库外。设备安装、启动和检查只在当轮明确授权后执行，普通打包不连接设备。

### 工具与官方资料

- [DevEco Studio 与 Command Line Tools 下载](https://developer.huawei.com/consumer/cn/deveco-studio/)
- [HarmonyOS 开发套件版本清单](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion/)
- [Command Line Tools 获取与配置](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-commandline-get-V14/)
- [命令行构建应用](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/ide-command-line-building-app/)
- [命令行模拟器](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-emulator-commandline)

下载匹配本机架构的 Command Line Tools，核对来源、文件大小和 SHA-256。解压到仓库外，按实际安装位置调整下方路径。用 `java -version`、`ohpm --version`、`hvigorw --version` 核对命令。已有 Stage 工程无需另行创建。

## 1. 环境

工程必须位于纯 ASCII 路径。Hvigor 6.26.9 会拒绝中文工程路径。

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export PATH="$HOME/install/command-line-tools/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"
```

普通开发机默认 `127.0.0.1:5555`。M3 视觉验收使用独立实例：

- AVD：`qinghui_parity_390`
- HDC：`127.0.0.1:15556`
- 屏幕：`1170 × 2532 @ 480dpi`
- 逻辑视口：`390 × 844vp`

不要操作 Android 的 `emulator-5554`。

## 2. 签名

`harmony/build-profile.json5` 保持 `signingConfigs: []`，因此普通
`hvigorw assembleHap` 只生成 unsigned HAP。签名由
`scripts/build-sign-install.sh` 完成：

1. 读取 SDK 的 OpenHarmony 调试证书模板；
2. 写入当前 HDC 目标 UDID；
3. 签名 profile；
4. 签名 HAP；
5. 验签；
6. 安装并启动 `EntryAbility`。

中间文件写入 `harmony/build/debug-signing/`，不会进入 Git。
真机或对外分发必须使用 AppGallery Connect 证书和 Profile。

## 3. 构建安装

### USB 真机覆盖安装

默认不连接设备。只有需求方当轮明确要求设备检查时，才执行本节安装和启动。

用数据线连接手机，开启开发者选项中的 USB 调试，解锁并确认允许这台 Mac 调试。准备好已经用该手机的调试 Profile 签过的清辉 HAP，在仓库根目录执行：

```bash
./harmony/scripts/install-device-hap.sh "/path/to/清辉清单.hap"
```

脚本只向已连接的 USB 设备执行 `hdc install -r`，保留应用数据，安装成功后可在手机上打开。只有一台 USB 设备时自动选中，多台时把 `hdc list targets -v` 中 USB 行的第一列作为第二个参数。工具默认查找本机 Command Line Tools，必要时可设置 `HDC_BIN`。

给新构建签名才需要 AGC 的调试证书（`.cer`）、包含目标手机 UDID 的调试 Profile（`.p7b`）以及证书对应的私钥和密码。签名材料保存在仓库外，已签名 HAP 可直接安装。


普通调试机：

```bash
cd harmony
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
./scripts/build-sign-install.sh
```

M3 parity 实例：

```bash
cd harmony
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export QH_HDC_TARGET=127.0.0.1:15556
./scripts/build-sign-install.sh
```

手工构建：

```bash
cd harmony
hvigorw --mode module \
  -p product=default \
  -p module=entry@default \
  -p buildMode=debug \
  assembleHap --no-daemon
```

启动：

```bash
hdc -t 127.0.0.1:15556 shell aa start \
  -a EntryAbility -b com.qinghui.tasks
```

组件目录：

```bash
hdc -t 127.0.0.1:15556 shell aa start \
  -a GalleryAbility -b com.qinghui.tasks
```

日志：

```bash
hdc -t 127.0.0.1:15556 shell hilog -x -T Qinghui
```

## 4. 静态检查

```bash
cd harmony
node scripts/check-gallery.mjs
bash -n scripts/build-sign-install.sh
python3 -m py_compile \
  scripts/verify-task-flow.py \
  scripts/seed-task-evidence.py \
  scripts/seed-parity-fixture.py \
  scripts/capture-m4b-evidence.py \
  scripts/seed-calendar-cross-day.py \
  scripts/capture-calendar-view-evidence.py \
  scripts/verify-calendar-views.py \
  scripts/verify-reminders.py
python3 -m py_compile \
  scripts/capture-form-kit-refresh-evidence.py
python3 -m py_compile \
  scripts/verify-external-calendar.py \
  scripts/verify-external-calendar-caldav.py \
  scripts/assemble-caldav-evidence.py \
  ../tools/caldav-e2e-server/server.py \
  ../tools/caldav-e2e-server/test_fixture.py
```

检查：

- Gallery 固定文案和颜色 token 未漂移；
- 49 个共享 SVG 与 media 资源、语义名清单和 `QhIcon` 映射一致；
- 页面和组件没有回归到直接调用 `QhGlyph`；
- 签名脚本语法有效；
- 设备脚本和 fixture seeder Python 语法有效。

## 5. 单元测试

纯构建不需要执行本节。只有代码或行为有改动，或需求方明确要求测试时，才运行下面的 Hypium 测试。默认不安装、不启动、不操作真机或模拟器；设备检查只在需求方当轮明确要求时执行。

```bash
cd harmony
ohpm install
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

最新 Hypium 数量与结果见[交付记录](../DELIVERY.md)。测试覆盖任务、重复、日历、
矩阵、图标、快速录入、编辑器、提醒、同步、外部日历缓存裁剪和任务备份隔离。

只有需求方明确要求设备检查，且已在指定设备安装本次调试 HAP 时，才用同一安装验证 RDB 迁移。
脚本会在该实例写入合成任务，报告保存在 `harmony/build/verification/database-lifecycle.json`。

```bash
QH_HDC_TARGET=127.0.0.1:15557 python3 harmony/scripts/verify-database-lifecycle.py --use-installed
```

## 5.1 共享行为向量

从仓库根目录执行完整校验：

```bash
cd harmony
./scripts/verify-behavior-vectors.sh
cd ..
python3 tools/behavior_vectors_compare.py \
  --actual docs/harmony/evidence/behavior-vectors.json
```

比较器应通过 68/68 项并返回 0，涵盖 quickAdd 34、repeat 6、matrix 7、
views 2、dateLabels 6、filters 13。排序和同步分页另由单测覆盖。脚本还会运行 `tools/testdata/behavior-vectors/` 下三个
负样例，确认字段错误、缺少 id 和多余 id 均退出 1。

只重新生成生产实际结果和 Hypium adapter：

```bash
cd harmony
node scripts/export-behavior-vectors.mjs
```

证据：

- `docs/harmony/evidence/behavior-vectors.json`
- `docs/harmony/evidence/behavior-vectors-comparator.txt`
- `docs/harmony/evidence/behavior-vectors-comparator.json`
- `docs/harmony/evidence/behavior-vectors-negatives/`

## 6. 统一 fixture

业务测试数据源：`design/parity/fixtures.json`。

```bash
cd ..
export QH_HDC_TARGET=127.0.0.1:15556
python3 harmony/scripts/seed-parity-fixture.py today
python3 harmony/scripts/seed-parity-fixture.py quickAdd
python3 harmony/scripts/seed-parity-fixture.py editor
python3 harmony/scripts/seed-parity-fixture.py calendar
python3 harmony/scripts/seed-parity-fixture.py matrix
```

seeder 会强制停止应用、按页面 `screens` 子集重置本地数据库并重启应用。
不要为截图手写业务任务。

## 7. 设备闭环

任务闭环：

```bash
export QH_HDC_TARGET=127.0.0.1:15556
python3 harmony/scripts/verify-task-flow.py
```

提醒设备验收：

```bash
cd harmony
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-reminders.py
```

脚本会重装应用、创建 2 分钟后任务、处理首次通知授权、采集提醒发布日志，
并用通知同款 `WantAgent` 参数冷启动到对应任务。当前模拟器在
`publishReminder` 阶段返回 1700002，报告会明确记录：

- 通知授权弹窗：已验证；
- 代理提醒实际发布：被系统控制名单阻止，`valid=0`；
- 任务深链：已验证；
- 通知触发、完成/稍后动作、改期和删除取消失败：未验证。

证据目录：`docs/harmony/evidence/reminders/`。

CalDAV 外部日历验收：

```bash
cd harmony
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-external-calendar-caldav.py
python3 scripts/assemble-caldav-evidence.py
python3 ../tools/caldav-e2e-server/test_fixture.py \
  --output ../docs/harmony/evidence/external-calendar-caldav/verification-protocol.json
```

脚本启动本地 CalDAV 夹具和临时清辉服务器，覆盖协议发现、子日历、六种只读
视图、刷新、认证/URL 失败、删除、重启、401、账号切换和退出清理。证据目录：
`docs/harmony/evidence/external-calendar-caldav/`。

历史任务截图：

```bash
python3 harmony/scripts/seed-task-evidence.py
```

M3 日历矩阵证据：

```bash
hdc -t 127.0.0.1:15556 shell snapshot_display \
  -f /data/local/tmp/calendar-light.jpeg
hdc -t 127.0.0.1:15556 file recv \
  /data/local/tmp/calendar-light.jpeg /tmp/calendar-light.jpeg
sips -s format png /tmp/calendar-light.jpeg \
  --out docs/harmony/evidence/calendar-matrix/calendar-light.png
sips --resampleWidth 390 \
  docs/harmony/evidence/calendar-matrix/calendar-light.png \
  --out docs/harmony/evidence/calendar-matrix/calendar-light-390.png
```

原图为 `1170×2532`，归一化图必须为 `390×844`。如果得到 `390×659`，
说明使用了旧的 `1320×2232 @ 480dpi` 实例，不能作为 M3 parity 证据。

M4a 快速录入、编辑器 Sheet、高级字段和今天区段卡证据在
`docs/harmony/evidence/parity-fix/`，同样保存原图和 `-390.png`。

## 8. 已知限制

- 手势导航条由系统绘制，颜色只检查连续性；
- Debug HAP 不能作为正式发布包；
- 当前使用 Command Line Tools 的全局 `hvigorw`，没有仓库 wrapper；
- HAP、签名中间文件和真实用户数据不进入 Git。

## 9. M7 验证命令与结果

```bash
cd harmony
hvigorw test --mode module -p product=default \
  -p module=entry@default --no-daemon
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/seed-tasks-meta-fixture.py all
python3 scripts/capture-tasks-meta-evidence.py
python3 scripts/verify-database-lifecycle.py
```

结果：

- Hypium 86/86 通过；
- HAP 构建、签名、安装成功；
- 全新安装 v2 与 v1→v2 升级通过，旧任务保留；
- 390×844 浅色/深色/200% 字号截图已保存到
  `docs/harmony/evidence/tasks-meta/`；
- `verify-tasks-meta.py` 为部分自动化，完整链路尚未在时间盒内稳定跑通，
  不得写成全量设备通过；
- 代理提醒仍受模拟器控制名单限制，通知实际触发未验证。
