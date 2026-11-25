# 500 条任务 Release 性能复测

日期：2026-11-18

## 设备与安装

- 设备：`emulator-5556`，AVD `qinghui_visual_api36`
- Android：16（API 36）
- 显示：1170×2532，480 dpi
- 模拟器启动参数：`-gpu host`；guest 报告 `ro.hardware.egl=emulation`
- 安装包：`1.2.0 (20)`，R8 Release
- Release SHA-256：`2562082e2e8d0765f8c34999b9bf1c05e7e278c0393148061ef5c37d61179087`
- 分 Tab 运行（`optimized-1..3`）device-tests SHA-256：
  `c0f91c0957a8cbff6e3b01ef22e4feb524b99096cc31cdc05b19f8ef97bcbcc2`
- 合并 Tab 运行（`optimized-4-aggregate`）device-tests SHA-256：
  `dddf6ba0829bf9e1ae647736a494a3880b6448c6b9f82089e164ef564875757f`

每组数据前均执行：

```bash
adb -s emulator-5556 install -r app/build/outputs/apk/release/app-release.apk
adb -s emulator-5556 shell cmd package compile -m speed-profile -f com.qinghui.tasks
adb -s emulator-5556 shell pm clear com.qinghui.tasks
```

随后运行：

```bash
adb -s emulator-5556 shell am instrument -w \
  -e class 'com.qinghui.tasks.DevicePerformanceTest#releaseNavigationExpansionAndFastPagingWith500Tasks' \
  com.qinghui.tasks.devicetests/androidx.test.runner.AndroidJUnitRunner
```

测试固定写入 500 条同日任务，并在 `finally` 中删除。`speed` 全量 AOT 也测过一轮，
没有稳定改善，反而出现更大抖动，因此记录采用更接近安装后基线配置的
`speed-profile`；`pm clear` 不清除 dexopt 状态。

## 文件

- `baseline-stage-*.log`：优化前，同一 Release 构建的 3 次逐帧阶段数据。
- `optimized-*.log`：优化后 3 次分 Tab 数据，以及 1 次合并 Tab 数据。
- `*-instrumentation.txt`：原始 instrumentation 结果；点击最大延迟断言失败。
- `simpleperf-default-install-main-symbols.txt`：普通 `adb install` 后主线程采样，
  仅用于确认解释执行占比，不作为帧门禁结果。

本目录只保留相关日志，不提交数据库、APK 或用户数据。
