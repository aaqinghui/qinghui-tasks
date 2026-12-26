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
- 助手运行时使用 `webview_flutter`、`webview_flutter_ohos` 及其平台实现承载隐藏
  WebView，遵循各自 MIT/BSD 类许可证。
- 应用通知、桌面卡片与平台适配代码使用 Android SDK、Apple SDK 和 HarmonyOS SDK，
  受对应平台 SDK 和工具许可约束。

## 清辉助手 Pi 运行时

应用内助手由仓内 `tools/agent-runtime/` 构建。运行 `scripts/fetch-agent-runtime.sh` 生成 `assets/agent/index.html`。

打包内容包含（直接依赖，按上游构建版本）：

- `@earendil-works/chord`、`@earendil-works/pi-ai`、`@earendil-works/pi-durable`、
  `@earendil-works/pi-schema` 1.8.0：MIT License；
- `markdown-it` 15.0.3：MIT License；
- `@google/genai` 及其传递依赖：Apache License 2.0；
- 其他随 `pi-ai` 打包的模型提供商 SDK 与传递依赖：按其各自许可证（MIT、BSD、
  Apache License 2.0 等）执行。

完整依赖清单和许可证原文可在本仓库
`tools/agent-runtime/package.json`、`tools/agent-runtime/package-lock.json` 及对应
`node_modules` 中核对。对外分发前应重新生成完整第三方许可清单。

发布 APK、IPA 或 HAP 前，发布者应使用固定版本的依赖许可工具生成完整清单，并随发布物
保留上游要求的版权和许可文本。本文件不是法律意见，也不替代对各上游许可证原文的核对。

## Go 与管理后台

- Go 服务端、CLI 和测试工具的直接与间接依赖见各自的 `go.mod`、`go.sum`。
- 管理后台的 JavaScript 依赖见 `web/admin/package.json` 和 `pnpm-lock.yaml`。

发布二进制、APK、HAP 或容器镜像前，发布者应使用固定版本的依赖许可工具生成完整的
第三方许可清单，并随发布物保留上游要求的版权和许可文本。例如，安装固定版本的
`go-licenses` 后执行：

```bash
(cd server && go-licenses report ./...)
(cd tools/qinghui-cli && go-licenses report ./...)
(cd web/admin && pnpm licenses list)
```

本文件不是法律意见，也不替代对各上游许可证原文的核对。
