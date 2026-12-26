# 清辉清单发布规范

仓库合并、服务器部署和发布安装包分别审批。默认只验证源码。准备版本时使用[更新日志模板](releases/TEMPLATE.md)，记录测试、签名、设备和数据迁移结果，未经发布确认不打标签或创建 Release。

## Flutter 应用

从干净的 `main` 准备候选版本。在 `pubspec.yaml` 设置递增版本，核对每个平台的应用身份、签名、版本号和现有数据的升级路径。旧 Android 包与 Flutter 包可能同名且数据库不同，必须先做可恢复备份和升级验收。运行 `./scripts/check-all.sh` 后使用 `./scripts/package-flutter.sh` 构建 Android 和鸿蒙候选包，iOS 依照 [CocoaPods 约定](adr/0004-ios-cocoapods.md)。验证真机安装、签名和校验值后再决定发布。原生历史版本见 [Releases](https://github.com/aaqinghui/qinghui-tasks/releases)。

## 服务端、CLI 与 Skill

服务端需先验证新旧协议、数据库备份和回滚。CLI 与外部 Skill 使用独立的 `qinghui-cli-vX.Y.Z` 标签，流程见 [发布手册](AGENT_RELEASE_RUNBOOK.md)。应用更新不会触发 CLI 发布。
