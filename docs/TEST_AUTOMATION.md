# 自动化测试与视觉回归

这份文档定义 Android 与 HarmonyOS 的测试分层、视觉基线规则和 CI 入口。目标不是“再多写一些测试”，而是把过去需要 AI 看截图、人工并排比对的回归检查，变成可以失败、可以定位、可以在 CI 重跑的断言。

## 1. 分层

以 [build.yml](../.github/workflows/build.yml) 和 [device-tests.yml](../.github/workflows/device-tests.yml) 为准。设备夜跑依赖 `QH_DEVICE_CI` 开关及自托管 runner，配置计划不代表执行成功。鸿蒙 Hypium 目前由本地工具链执行。

| 层 | Android | HarmonyOS | 设备 | 进 CI |
| --- | --- | --- | --- | --- |
| L0 领域逻辑 | JUnit，`app/src/test` | Hypium，`harmony/entry/src/test` | 否 | Android PR，鸿蒙本地 |
| L1 语义 UI | Compose UI Test，`app/src/androidTest` | `@ohos.uitest`/现有 `verify-*.py` | Android 是；鸿蒙是 | 设备工作流另行编译执行 |
| L2 视觉回归 | Roborazzi + Robolectric JVM 签名；设备截图签名 | 截图 + 感知哈希/颜色网格签名 | Android JVM 否；鸿蒙是 | Android 每 PR；鸿蒙夜跑 |
| L3 设备冒烟 | `tools/run_android_device_tests.sh` | `harmony/scripts/run-device-tests.sh` | 是 | 自托管夜跑 |
| L4 AI/人工 | 新页面、跨端并排审美、探索性缺陷 | 同左 | 是 | 仅新设计/发布前 |

L2 的视觉基线不保存截图到 Git。仓库只提交很小的 JSON 签名（感知哈希、16×16 颜色网格、状态栏/内容/导航栏区域颜色），截图写入 `build/reports/visual` 或 `docs/**/evidence` 并保持 Git 忽略。

## 2. Android

### 2.1 JVM 视觉回归

`app/src/test/java/com/qinghui/tasks/visual/`：

- `VisualRegressionTest.kt`：Roborazzi 在 JVM 渲染 Compose 场景，不启动模拟器。
- `VisualSignature.kt`：计算 dHash、颜色网格和区域颜色，与 `app/src/test/resources/visual/*.json` 比较；同时支持语义树快照（`*.semantics.txt`）。
- 当前场景：任务页浅色/深色/200% 字体/长文本、矩阵浅色/深色、日历月视图、遮罩层。任务页场景覆盖已完成分组、标签、置顶和拖动把手。

命令：

```bash
# 首次或有意改版后更新基线
QH_VISUAL_UPDATE=1 ./gradlew :app:testDebugUnitTest --tests '*VisualRegressionTest'

# 日常回归（CI 使用这一条）
./gradlew :app:testDebugUnitTest
```

失败时：

- 差异原因写在测试输出（哈希距离、颜色网格坐标、区域颜色、语义树行号）。
- 实际截图和语义树在 `build/reports/visual/<scene>.png`、`<scene>.semantics.txt`。

阈值：JVM 版 `VisualSignature.kt` 用 dHash ≤ 20、颜色网格单通道 ≤ 40、区域颜色 ≤ 20，容忍不同 OS 的字体/抗锯齿差异；设备版 `tools/visual_signature.py` 默认 dHash ≤ 8、网格 ≤ 12、区域 ≤ 8，在固定模拟器上更严格。基线在 macOS arm64 录制；JVM 阈值已放宽以容忍 Linux/macOS 字体与抗锯齿差异。若 CI 仍出现跨 OS 误报，应把视觉任务迁到与基线相同的 macOS runner，而不是继续放宽阈值。

### 2.2 设备截图基线

`tools/qh_page_goldens.sh` 通过 `QhGoldenSeedActivity` 生成固定场景，现有 26 张页面截图（浅色、深色、200% 字体）。稳定场景自动调用 `tools/visual_signature.py` 比较；当前自动判定集合是快速录入和设置页的浅色/深色共 5 张。`today-*`/`inbox-*`/`matrix-*` 依赖种子任务，`calendar-*` 会受种子状态影响，`agenda-*` 有当前时间线，`task-editor-*` 有光标闪烁，`*-font200` 有字体切换重排，这些只保留基线供人工复核；任务页、矩阵和日历的视觉回归由 JVM 场景承担。

```bash
# 指定本批独立设备
QH_ANDROID_SERIAL=emulator-5556 QH_VISUAL_UPDATE=1 bash tools/qh_page_goldens.sh
QH_ANDROID_SERIAL=emulator-5556 bash tools/qh_page_goldens.sh
```

基线在 `test-baselines/android/pages/*.json`；自动判定场景在 `qh_page_goldens.sh` 的 `VISUAL_CHECK_SCENES` 白名单中。未录制基线的场景会跳过并提示。设备截图覆盖真实状态栏、导航栏和弹层遮罩，这部分是 JVM 截图无法验证的。

### 2.3 设备测试入口

```bash
QH_TEST_SERIAL=emulator-5556 bash tools/run_android_device_tests.sh
```

脚本会安装 debug APK、运行全部 Compose instrumentation，再跑页面截图基线。`QH_VISUAL_UPDATE=1` 可透传给截图步骤。

### 2.4 CI

`.github/workflows/build.yml` 的 Android job 已经运行 `:app:testDebugUnitTest`，因此 JVM 视觉/语义回归会随每个 PR 执行。设备测试在 `.github/workflows/device-tests.yml`，只在仓库变量 `QH_DEVICE_CI=true` 时由自托管 macOS runner 执行；没有设备时不会阻塞主 CI。

## 3. HarmonyOS

### 3.1 逻辑测试

`hvigorw test` 只跑 `harmony/entry/src/test` 的 Hypium 单测，不需要设备。当前 564 项通过。

```bash
cd harmony
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

### 3.2 设备 UI 与视觉基线

`harmony/scripts/verify-task-flow.py` 已在真实模拟器上覆盖：空态、快速录入、保存、任务详情、完成、撤销、重启持久化；每个关键画面（空态、快速录入、键盘、任务列表、详情、矩阵、设置）同时调用 `tools/visual_signature.py` 与 `test-baselines/harmony/pages/*.json` 比较。页面顶部 450px（状态栏、标题和日期）被掩码，避免日期/时钟每天变化造成假失败；状态栏颜色仍参与区域比较。

`harmony/scripts/run-device-tests.sh` 是统一入口：

```bash
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export PATH="$HOME/install/command-line-tools/bin:$PATH"
QH_HDC_TARGET=127.0.0.1:5555 bash harmony/scripts/run-device-tests.sh
```

它会构建、签名、安装 HAP，依次运行 `verify-task-flow.py` 和 `verify-drawer-drag.py`，日志写入 `harmony/build/device-tests/`，任一失败返回非零。`QH_SKIP_INSTALL=1` 可跳过安装，`QH_DEVICE_TESTS="verify-task-flow.py verify-drawer-drag.py"` 可自定义脚本。

### 3.3 更新鸿蒙基线

```bash
QH_VISUAL_UPDATE=1 QH_HAP=<signed.hap> QH_HDC_TARGET=127.0.0.1:5555 \
  python3 harmony/scripts/verify-task-flow.py
```

基线在 `test-baselines/harmony/pages/`。截图仍写入 `docs/harmony/evidence/tasks/`，由 Git 忽略。

### 3.4 CI

`.github/workflows/device-tests.yml` 的 Harmony job 与 Android job 一样由 `QH_DEVICE_CI=true` 控制，使用带鸿蒙模拟器的自托管 macOS runner。GitHub 托管的 Linux/Windows runner 没有官方鸿蒙模拟器，因此不把鸿蒙设备测试放进默认 PR 门禁。

## 4. 视觉签名规则

`tools/visual_signature.py`：

- `update IMAGE --baseline FILE`：写入签名。
- `check IMAGE --baseline FILE`：比较并在失败时返回 1。
- `--mask-top-px/--mask-bottom-px`：排除状态栏、时钟、日期标题等不稳定区域。
- 签名内容：dHash（64 位）、16×16 RGB 网格、状态/内容/导航三个区域的平均色。
- 阈值：哈希距离 8、网格单通道 12、区域 8。跨端不比较像素；只比较同端基线。

Android JVM 版 `VisualSignature.kt` 使用相同字段、更宽阈值；设备版和鸿蒙版在固定设备上使用严格阈值。

## 5. 新增场景

**Android JVM**：在 `VisualRegressionTest.kt` 增加测试，用固定任务/固定日期渲染；先 `QH_VISUAL_UPDATE=1` 录制，再提交 `app/src/test/resources/visual/<scene>.json` 和 `.semantics.txt`。

**Android 设备**：在 `qh_page_goldens.sh` 的 seed 场景里增加 `capture`，用 `QH_VISUAL_UPDATE=1` 录制，提交 `test-baselines/android/pages/<scene>.json`。

**Harmony**：在对应 `verify-*.py` 的稳定画面调用 `capture`（它会自动比较/录制），或新增一个 `verify-*.py` 并加入 `run-device-tests.sh` 的 `DEFAULT_TESTS`。

## 6. 边界

- JVM 视觉测试只跑 debug，不验证 R8 release、真实系统栏、IME、权限弹窗；这些留在设备层。
- Roborazzi/Robolectric 截图与录制机器的 OS/CPU 绑定；CI 固定 Linux x86_64。
- 鸿蒙视觉基线固定模拟器分辨率、DPI、字号、主题和语言；换设备必须重录。
- 跨端并排图仍用于人工/AI 审美评审，不做像素相等门禁。
- 旧 `harmony/scripts/verify-*.py` 中仍有需要参数或特定设备的脚本；`run-device-tests.sh` 默认只跑已验证的两条，扩展前先在目标设备确认。
- 视觉基线不是设计评审的替代品；新页面、改版和跨端差异仍需人工/AI 看一次。
