# Android Qh Gallery 设备验收

日期：2026-11-17

设备：`emulator-5556`（`sdk_phone64_arm64`，1080×2400）

测试数据：仅使用固定组件文案和本地测试任务 `QhTaskRow test`，没有真实用户数据。

## 构建与自动化

以下命令全部通过：

```bash
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
./gradlew :app:lintDebug
./gradlew :app:assembleDebugAndroidTest
./gradlew :app:assembleRelease :device-tests:assembleDebug
```

- JVM 单测：59 个，0 失败。
- Lint：0 error，87 warning。
- Compose 交互回归：24 个，42.942 秒，全部通过。
- Release 黑盒性能回归：2 个，11.243 秒，全部通过。
- `tools/qh_usage_audit.sh`：页面层 Material3 视觉组件 0；45 个唯一 Material
  图标；2 个原生日期/时间选择器导入（旧 `TaskEditorDialog` 死代码）。

## Gallery 走查

安装和启动：

```bash
adb -s emulator-5556 install -r app/build/outputs/apk/debug/app-debug.apk
adb -s emulator-5556 shell am start -W -n com.qinghui.tasks/.QhGalleryActivity
```

结果：

- 浅色冷启动 `TotalTime=1029ms`，状态 `ok`。
- 系统深色模式冷启动 `TotalTime=1367ms`，状态 `ok`。
- 页面内“浅色/深色”切换可用；截图包含状态栏与系统导航栏。
- Gallery 顺序与 `design/parity/components.json` 对应，数据与共享 JSON 字节一致。

截图：

![Gallery 浅色](evidence/gallery-light.png)

![Gallery 深色](evidence/gallery-dark.png)

![QhTaskRow 与反馈组件状态](evidence/gallery-states.png)

## 核心业务回归

```bash
adb -s emulator-5556 shell am start -W -n com.qinghui.tasks/.MainActivity
```

结果：

- 任务页冷启动 `TotalTime=1347ms`，状态 `ok`。
- 点击 FAB 打开快速录入，输入固定任务后用“添加任务”保存成功，页面显示
  `1 项待完成`。
- 点击任务行打开编辑器，控件树包含“保存任务”“更多设置”和标题
  `QhTaskRow test`。
- 系统返回关闭编辑器并回到任务页，任务行仍显示完成框和“生活”分类。
- `QhTaskRow` 交互测试覆盖完成回调、长按快捷操作、重复实例“跳过本次”菜单
  和外部日程只读展示。

截图：

![任务页 QhTaskRow 回归](evidence/task-page-light.png)

## 性能观察

500 条任务 Release 黑盒结果：

| 指标 | 结果 |
| --- | --- |
| 15 次 Tab 点击到辅助内容可读 | 中位 `216.09ms`，最大 `259.95ms` |
| Tab 窗口帧 P50 / P95 / 最大 | `38.60 / 67.64 / 83.64ms` |
| 月历展开窗口帧 P50 / P95 / 最大 | `28.24 / 61.94 / 64.25ms` |
| 快速录入 IME 间隙 | `0px` |

点击延迟满足 `<300ms`，但当前 `emulator-5556` / SwiftShader 环境的帧 P95 仍高于
`docs/PERFORMANCE.md` 的 `<=25ms` 门禁。该结果与既有模拟器基线一致，不能作为
实体机流畅度通过证据；本轮没有降低门禁或把帧数据写成通过。

## 残余验收

- 截图尚未缩放到 390 宽，也未与 HarmonyOS 同状态截图并排比对。
- 深色业务页和 200% 字号尚未保存截图。
- Gallery 的日期/时间选择器需要交互打开，主截图只展示入口与禁用态。
