# 清辉清单 HarmonyOS 构建与签名

## 1. 环境

工程必须位于纯 ASCII 路径。Hvigor 6.26.9 会拒绝中文工程路径。

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export PATH="$HOME/install/command-line-tools/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"
hdc list targets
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
```

检查：

- Gallery 固定文案和颜色 token 未漂移；
- 46 个共享 SVG 与 media 资源、语义名清单和 `QhIcon` 映射一致；
- 页面和组件没有回归到直接调用 `QhGlyph`；
- 签名脚本语法有效；
- 设备脚本和 fixture seeder Python 语法有效。

## 5. 单元测试

```bash
cd harmony
ohpm install
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

当前 73 个 Hypium 用例：

- 任务日期、标题、排序、视图和软删除 7 个；
- 重复日/周/月/年、结束、跳过、override 10 个；
- 月网格、跨月投影、矩阵归属与分类 5 个；
- 共享图标数量、唯一性、高频覆盖、颜色解析和旧名称映射 5 个；
- 快速录入 15 个；
- 检查项/提醒 JSON 3 个；
- 编辑器签名、日期 pill 和标签去重 3 个。
- 日历六视图范围、时间轴、列表、年计数和 ARGB tint 7 个。
- 共享行为向量 8 个，覆盖五类数量与边界、生产结果、共享输入反例和负向 shape。
- 提醒计划/动作 10 个，覆盖多提醒、窗口、上限、重复实例、时区、清理和深链。

## 5.1 共享行为向量

从仓库根目录执行完整校验：

```bash
cd harmony
./scripts/verify-behavior-vectors.sh
cd ..
python3 tools/behavior_vectors_compare.py \
  --actual docs/harmony/evidence/behavior-vectors.json
```

结果应为 25/25、退出码 0，分类通过数为 quickAdd 5、repeat 6、matrix 6、
views 2、dateLabels 6。脚本还会运行 `tools/testdata/behavior-vectors/` 下三个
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
