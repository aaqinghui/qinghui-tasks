[清辉清单](../README.md)　/　开发与自部署

# 开发者指南

想安装应用或配置同步？请从[使用手册](guide/README.md)开始。本文提供源码、工具链、自部署和贡献入口。

## 选择入口

| 目标 | 参考 |
| --- | --- |
| 运行和修改应用 | [开发约定与固定工具链](../AGENTS.md) · [Flutter 架构](ARCHITECTURE.md) · [分支规范](BRANCHING.md) |
| 自部署清辉同步服务 | [服务端说明](../server/README.md) · [Docker Compose](../server/docker-compose.yml) · [管理后台](ADMIN_CONSOLE.md) |
| 在终端管理任务 | [CLI 安装与设备登录](../tools/qinghui-cli/README.md) · [外部 AI Skill](../.agents/skills/qinghui-tasks/SKILL.md) |
| 修改数据和同步 | [开发规范](SYNC_DEVELOPMENT.md) · [HTTP API](API.md) · [同步契约](../tools/testdata/sync-contract/v1.json) |
| 修改清辉助手 | [模型、工具与审批契约](ASSISTANT_ARCHITECTURE.md) |
| 使用 AI 辅助开发 | [从需求到交付](AI_DEVELOPMENT.md) · [项目技能](../.agents/skills/) |
| 核对版本和交付内容 | [交付记录](MIGRATION_STATUS.md) · [发布规范](RELEASING.md) · [项目简介和截图规范](media/README.md) |

Android、iOS 与鸿蒙共享 Flutter 界面和 Dart 业务逻辑。任务以本机 SQLite 为准，业务写入和待同步变更放在同一事务中。桌面小组件和通知将操作交给 Dart 处理，平台权限和后台执行能力需要分别验证。

## 从源码开始

在仓库根目录按 [AGENTS.md](../AGENTS.md) 准备工具链。先确认使用的是预期的工作树与 SDK，再执行以下命令。

```sh
./scripts/bootstrap.sh
./scripts/check.sh
```

只需准备 Flutter 依赖时可运行 `flutter pub get --enforce-lockfile`。常规检查还会构建助手运行包并执行相关测试。安装 Go、Node 26 和 Python 3 后，`./scripts/check-all.sh` 可检查管理后台、服务端、CLI 和本地集成，也可传入 `server`、`cli`、`admin` 或 `integration` 选择范围。

- **Android**　核对应用 ID、签名来源和数据升级路径。正式分发与日常调试请遵循[发布规范](RELEASING.md)。
- **iOS**　按 [CocoaPods 约定](adr/0004-ios-cocoapods.md)配置。模拟器构建可使用 `cd ios && pod install && cd .. && flutter build ios --simulator --no-codesign --no-pub`。
- **鸿蒙**　按项目固定的 CPF 版本准备 Flutter 和 Command Line Tools。未签名构建入口为 `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/build-ohos.sh`，占位符换为本机路径。设备签名材料留在本机。

## 参与改进

1. 先在 [Issues](https://github.com/aaqinghui/qinghui-tasks/issues) 查找相同问题。说明触发步骤、用户期望和需要保留的现有行为，复现数据使用虚构内容。
2. 按[分支规范](BRANCHING.md)建立工作树。界面改动先核对[体验原则](UI_DESIGN_PRINCIPLES.md)、[界面规范](UI_PARITY.md)、[组件目录](UI_COMPONENTS.md)、[动效](UI_MOTION.md)与[交互规则](UI_INTERACTION_RULES.md)。
3. 修复前留下能复现问题的用例。数据变更核对离线重开、同步、备份恢复和另一端实际结果。系统能力按[测试指南](TESTING.md)和[界面验收](TESTING.md#ui-checks)分别记录主机、构建、设备证据。
4. 提交前检查差异和隐私。不要把证书、密钥、真实账号、个人备份、任务截图或数据库放入 Git。

涉及旧安装迁移时，按[升级与离线核对手册](HANDOFF.md)使用隔离副本。在项目根目录运行以下命令，参数替换为仓库外文件。比较工具仅覆盖手册列出的实体。

```sh
dart run tool/handoff_check.dart backup "../before.json"
dart run tool/handoff_check.dart compare "../before.json" "../after.json"
```

## 设计依据与历史资料

- [设计资源与测试向量](../design/) · [架构决策](adr/) · [个人同步早期范围](adr/0005-personal-sync-scope.md)
- [原迁移计划](../MIGRATION_PLAN.md) · [历史快照](reference/legacy/) · [逐页验收](acceptance/README.md) · [Android 首轮结果](acceptance/ANDROID.md)
- [MIT 许可证](../LICENSE) · [第三方项目与致谢](../THIRD_PARTY_NOTICES.md)

历史资料用于追溯决策，当前功能与支持范围以各版本的更新日志、源码及相应验证记录为准。
