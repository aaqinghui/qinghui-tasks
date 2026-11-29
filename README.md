<p align="center">
  <img src="harmony/entry/src/main/resources/base/media/app_icon.svg" width="88" alt="清辉清单图标">
</p>

<h1 align="center">清辉清单</h1>

<p align="center">
  <strong>本地优先、可自托管的任务与日程应用</strong><br>
  Android · HarmonyOS · Go 服务端 · CLI / Agent
</p>

<p align="center">
  <a href="https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.1">CLI 0.3.1</a>
  ·
  <a href="LICENSE">MIT License</a>
  ·
  <a href="SECURITY.md">安全报告</a>
  ·
  <a href="docs/ROADMAP.md">路线图</a>
</p>

清辉清单把任务、清单、标签、重复规则、提醒和日历放在同一套数据模型里。
默认离线可用；配置服务器后，设备之间用 revision 增量同步。也可以接思源和
S3 兼容存储，做兼容同步或备份。

它适合希望自己掌握任务数据、同时使用 Android 和 HarmonyOS 的人。服务端是
可选的自托管组件，不是必须登录的云服务。

## 现在能做什么

| 模块 | 能力 |
| --- | --- |
| 任务与收集 | 收集箱、今天、未来 7 天、清单、分类、标签、父子任务、检查项、提醒和软删除 |
| 日历与计划 | 列表、年、月、周、3 日和日视图；月历跟手翻页、时间段创建、跨日任务和矩阵四象限 |
| 快速录入 | 中文日期时间、`#标签`、`@清单`、`!高/!p1` 和“提前 30 分钟” |
| 重复任务 | 日、周、月、年规则，按查询窗口动态投影，可单独完成、跳过或编辑本次 |
| 多端同步 | 清辉服务器 revision 同步、冲突保留、mutation 幂等；思源和 S3 作为兼容路线 |
| 桌面与通知 | Android 今日、周历、快速添加入口；通知完成与延后动作 |
| 对外开放 | Go 服务端、管理后台、`qinghui` CLI，以及供 Agent 使用的设备登录和任务命令 |

## 项目组成

| 组件 | 技术 | 当前状态 |
| --- | --- | --- |
| Android | Kotlin、Jetpack Compose、SQLite | 1.8.1（55），主要开发线 |
| HarmonyOS | ArkTS、ArkUI、Stage 模型 | 0.3.18（23），预览版 |
| 服务端 | Go、GORM、MySQL / SQLite | 可自托管 |
| CLI | Go、Cobra | 0.3.1，已发布构建 |
| iOS | SwiftUI | 开发中，尚不可交付 |

## 架构一眼

```text
Android / HarmonyOS / CLI
            │
       清辉服务端 (Go)
        ├─ 账号、工作区与 revision 同步
        ├─ 外部日历（ICS / CalDAV）只读连接器
        └─ 管理后台与调用审计

本地 SQLite 始终是离线工作副本；服务端不可用时，核心任务流仍可用。
```

## 快速开始

### Android

```bash
./gradlew :app:assembleDebug
```

输出在 `app/build/outputs/apk/debug/app-debug.apk`。`local.properties` 需要指向
本机 Android SDK；它不会提交到 Git。

### 自托管服务端

```bash
cd server
cp .env.example .env
# 修改 MYSQL_PASSWORD、MYSQL_ROOT_PASSWORD 和 QINGHUI_SECRET_KEY
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

首个注册账号成为实例管理员。生产部署请使用 HTTPS、关闭不需要的自助注册，
并参考 [服务端说明](server/README.md) 和 [API 文档](docs/API.md)。

### CLI 与 Agent

CLI 和 Codex Skill 可以从
[GitHub Release](https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.1)
下载，不需要拉源码编译。安装、设备登录和命令示例见
[CLI 说明](tools/qinghui-cli/README.md#安装发布版)。

### HarmonyOS

HarmonyOS 工程位于 `harmony/`，需要 DevEco Studio 或 Command Line Tools、
HarmonyOS SDK API 26 和 Hvigor。工程路径必须只含 ASCII 字符。构建和签名步骤见
[HarmonyOS 环境](docs/HARMONYOS_SETUP.md) 与 [构建说明](docs/harmony/BUILD.md)。

## 当前状态与限制

- Android 是默认行为参照，HarmonyOS 仍在逐批对齐和真机验收。
- HarmonyOS 代理提醒需要平台审批；当前模拟器无法代表真实通知交付。
- iOS 工程存在，但还不能作为可交付客户端。
- 仓库中的 Android release 仍使用本机 debug 签名，不是正式发布签名。
- 外部日历已用隔离服务验收，真实第三方 CalDAV/ICS 服务仍需按环境核对。
- 本仓库不包含滴答清单 APK、商标、图标、截图或专有素材。

## 设计与文档

- [设计手册](design/ui-guide.html) · [PDF](design/清辉清单界面设计手册.pdf) · [可操作布局稿](design/layout-preview-v2.html)
- [产品目标](docs/PRODUCT.md) · [架构](docs/ARCHITECTURE.md) · [数据模型](docs/DATA_MODEL.md)
- [API](docs/API.md) · [用户系统](docs/USER_SYSTEM.md) · [管理后台](docs/ADMIN_CONSOLE.md)
- [双端界面基础](docs/UI_FOUNDATION.md) · [新页面设计与组件选用](docs/UI_BUILD_GUIDE.md)
- [同步集成](docs/SYNC_INTEGRATION.md) · [交付记录](docs/DELIVERY.md) · [性能说明](docs/PERFORMANCE.md)

## 开发与贡献

项目使用 `main` 作为唯一主干。功能分支提交前请阅读
[分支流程](docs/BRANCHING.md) 和仓库级 [开发约定](AGENTS.md)。常用检查：

```bash
./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug
(cd server && go test ./... && go vet ./...)
(cd tools/qinghui-cli && go test ./... && go vet ./...)
(cd web/admin && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test)
```

欢迎提交 Issue 和 Pull Request。改动公共组件、数据模型或同步协议前，请先在
Issue 中说明用户场景和兼容性影响。

## 安全与许可

安全问题请使用 GitHub 的私密漏洞报告，详见 [SECURITY.md](SECURITY.md)。

项目代码采用 [MIT License](LICENSE)。第三方组件、平台 SDK 和图标继续遵循各自
许可证，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
