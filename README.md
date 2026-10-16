# 清辉清单

清辉清单是一个以 Android 原生体验为先的个人任务管理器。首版采用 Kotlin、Jetpack Compose 和 SQLite，界面与交互参考常见待办产品的任务列表模式，视觉与资源由本项目独立实现。

## 构建

```bash
./gradlew assembleDebug
```

调试 APK 输出到 `app/build/outputs/apk/debug/app-debug.apk`。工程使用本机 Android SDK 的 `local.properties`，该文件不会提交到 Git。

## 数据与同步

- 本机任务保存在应用私有目录的 SQLite 数据库中。
- 思源连接设置用于访问 `siyuan-plugin-task-note-management` 的 `reminder.json`；API Token 用 Android Keystore 加密后保存。
- 原始滴答清单 APK 仅供本机静态分析，不属于应用资源或 Git 提交内容。
