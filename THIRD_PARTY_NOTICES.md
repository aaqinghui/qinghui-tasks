# 第三方声明

本项目代码采用 [MIT License](LICENSE)。仓库中的第三方组件、SDK 和视觉素材继续
遵循各自许可证，MIT License 不会替换这些条款。

## 视觉素材

`design/icons/svg/` 中的图标以 Google Material Symbols Rounded 的语义和几何为
参考，按本项目网格重绘。Material Symbols / Material Design Icons 使用 Apache
License 2.0，许可原文保存在
[`design/icons/LICENSE-APACHE-2.0`](design/icons/LICENSE-APACHE-2.0)。

## 运行依赖

- Flutter 与 Dart SDK 使用各自发行物附带的 BSD 类许可证。
- `pubspec.lock` 与 `pubspec.lock.ohos` 中直接和间接使用的 Dart 包遵循各包许可证，
  主要包括 MIT、BSD 与 Apache License 2.0；发布包中应保留其版权和许可文本。
- SQLite 使用公有领域许可；应用通过 `sqlite3_flutter_libs` 打包 SQLite。
- 应用通知、桌面卡片与平台适配代码使用 Android SDK、Apple SDK 和 HarmonyOS SDK，
  受对应平台 SDK 和工具许可约束。

发布 APK、IPA 或 HAP 前，发布者应使用固定版本的依赖许可工具生成完整清单，并随发布物
保留上游要求的版权和许可文本。本文件不是法律意见，也不替代对各上游许可证原文的核对。
