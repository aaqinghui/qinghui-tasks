# 清辉清单发布规范

仓库合并、服务器部署和发布安装包分别审批。默认只验证源码。准备版本时使用[更新日志模板](releases/TEMPLATE.md)，记录测试、签名、设备和数据迁移结果，未经发布确认不打标签或创建 Release。

## Flutter 应用

从干净的 `main` 准备候选版本。在 `pubspec.yaml` 设置递增版本，同步“关于清辉清单”、鸿蒙 `ohos/AppScope/app.json5` 及 iOS 分享和小组件扩展的三套配置。Android 与 iOS 主应用跟随 Flutter 版本，鸿蒙版本码单独递增。核对每个平台的应用身份和签名。原生 Android 1.11.0 与当前 Flutter 包名相同且数据库不同，必须先做[可恢复备份和升级验收](HANDOFF.md)。运行 `./scripts/check-all.sh` 后使用 `./scripts/package-flutter.sh` 构建 Android 和鸿蒙候选包，iOS 依照 [CocoaPods 约定](adr/0004-ios-cocoapods.md)。验证真机安装、签名和校验值后再决定发布。原生历史版本见 [Releases](https://github.com/aaqinghui/qinghui-tasks/releases)。

## 项目首页与发布说明

首页使用[清辉封面](media/qinghui.svg)，另见[项目简介、真实截图计划与发布前核对](media/README.md)。发布说明面向使用者，安装包文件名、最低系统要求及已验证平台按实际产物填写。构建、测试和迁移证据单独保存在发布前审查记录中。1.12.0 见[更新日志](releases/v1.12.0.md)与[发布前审查](releases/v1.12.0-review.md)。

## 服务端、CLI 与 Skill

服务端需先验证新旧协议、数据库备份和回滚。CLI 与外部 Skill 使用独立的 `qinghui-cli-vX.Y.Z` 标签，流程见 [发布手册](AGENT_RELEASE_RUNBOOK.md)。应用更新不会触发 CLI 发布。
