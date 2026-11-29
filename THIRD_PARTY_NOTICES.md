# 第三方声明

本项目代码采用 [MIT License](LICENSE)。仓库中的第三方组件、平台 SDK 和视觉素材
继续遵循各自许可证，MIT License 不会替换这些条款。

## 视觉素材

`design/icons/svg/` 中的图标以 Google Material Symbols Rounded 的语义和几何为参考，
按本项目网格重绘。Material Symbols / Material Design Icons 使用 Apache License 2.0，
许可原文保存在 [`design/icons/LICENSE-APACHE-2.0`](design/icons/LICENSE-APACHE-2.0)。

## 构建依赖

- Android 工程使用 Android SDK、AndroidX 和 Jetpack Compose，相关组件通常采用
  Apache License 2.0，具体以各依赖包附带的许可证为准。
- HarmonyOS 工程使用 HarmonyOS SDK、ArkUI 和 Hypium，受华为相应 SDK/工具许可约束。
- Go 服务端、CLI 和测试工具的直接与间接依赖见各自的 `go.mod`、`go.sum`。
- 管理后台的 JavaScript 依赖见 `web/admin/package.json` 和 `pnpm-lock.yaml`。

发布二进制、APK、HAP 或容器镜像前，发布者应使用依赖许可工具生成完整的第三方许可
清单，并随发布物保留上游要求的版权和许可文本。例如：

```bash
(cd server && go run github.com/google/go-licenses@latest report ./...)
(cd tools/qinghui-cli && go run github.com/google/go-licenses@latest report ./...)
(cd web/admin && pnpm licenses list)
```

本文件不是法律意见，也不替代对各上游许可证原文的核对。
