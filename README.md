<p align="center">
  <img src="harmony/entry/src/main/resources/base/media/app_icon.svg" width="84" alt="清辉清单图标">
</p>

<h1 align="center">清辉清单</h1>

<p align="center">
  <strong>本地优先的待办、日程与提醒应用</strong><br>
  手机离线可用，需要时再接入你自己托管的多端同步服务
</p>

<p align="center">
  Android · HarmonyOS · Go 服务端 · CLI / Agent
</p>

<p align="center">
  <a href="https://github.com/aaqinghui/qinghui-tasks/releases/tag/v1.11.0">下载 Android 1.11.0</a>
  ·
  <a href="https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.3">CLI 0.3.3</a>
  ·
  <a href="LICENSE">MIT License</a>
  ·
  <a href="SECURITY.md">安全报告</a>
</p>

清辉清单把任务、日期、提醒和日历放在同一处。它先在本机工作：不注册、不连服务器也能收集任务、安排今天、设置提醒和查看日历。当你有第二台设备，或者希望 Agent 通过 CLI 操作同一份任务时，再部署可选的服务端。

它不是“必须联网才能用的云待办”。本地数据是默认事实源，服务器只是多端协作层；服务器不可用时，手机端仍可继续离线使用。

## 下载与安装

### Android

从 [最新 Release](https://github.com/aaqinghui/qinghui-tasks/releases/tag/v1.11.0) 下载：

```text
qinghui-android-1.11.0-59.apk
```

正式包使用 `com.qinghui.tasks` 和 release keystore 签名。Release 同时提供同名 `.sha256` 校验文件。目前没有应用商店安装包。

### HarmonyOS

HarmonyOS 客户端在当前阶段从源码构建，尚未随 GitHub Release 分发安装包。构建、调试签名和安装步骤见：

- [HarmonyOS 环境](docs/HARMONYOS_SETUP.md)
- [HarmonyOS 构建说明](docs/harmony/BUILD.md)

### CLI / Skill

CLI 和 Skill 是两个独立资产，从 [`qinghui-cli-v0.3.3`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.3) 下载。安装、设备登录和校验步骤见 [CLI 说明](tools/qinghui-cli/README.md#安装发布版)。

CLI 不维护本地任务库，需要连接你自己的清辉服务端：

```bash
qinghui auth login begin --server https://tasks.example.com --json
```

## 它适合什么场景

| 你的需求 | 使用方式 | 你会得到 |
| --- | --- | --- |
| 只在一个手机上记任务 | 安装客户端，不登录 | 离线任务、提醒、日历和本地备份 |
| 手机与另一台设备共用任务 | 部署服务端，在两端登录 | 工作区隔离、revision 增量同步、冲突保留 |
| 用脚本或 Agent 管理日程 | 服务端 + CLI / Skill | 结构化 JSON 输出、幂等写入、可审批的工具调用 |
| 自己运营一套实例 | 服务端 + 管理后台 | 账号、任务量、同步和 CLI 调用的只读运行面板 |

## 主要能力

| 模块 | 能力 |
| --- | --- |
| 任务与收集 | 收集箱、今天、未来 7 天、清单、分类、标签、父子任务、检查项、优先级和软删除 |
| 时间与提醒 | 日期、时间、截止日、多提醒、全天任务和重复规则（日/周/月/年/农历每年） |
| 快速录入 | 中文日期时间、`#标签`、`@清单`、`!高/!p1`、“提前 30 分钟”等自然写法 |
| 日历 | 列表、年、月、周、3 日和日视图；月历跟手翻页、跨日任务、空白时段创建、农历/节气/节假日 |
| 矩阵 | 按紧急度与重要度分四象限；整卡打开任务，不在矩阵里误触完成 |
| 历史与恢复 | 最近删除支持恢复或彻底删除；保留时间可选 7/30/90 天或永久；完成操作可撤销 |
| 多端同步 | 账号、工作区、revision 拉取/推送、mutation 幂等和同步冲突保留 |
| 备份 | 本地 JSON、S3 兼容存储和 HTTP 增量同步 |
| 外部日历 | ICS / WebCal 与 CalDAV 只读订阅；外部日程不写入任务表，也不进入任务统计；助手和 CLI 可只读查询 |
| 桌面与通知 | Android 今日、周历、快速添加入口；通知完成和延后动作 |
| 清辉助手 | Android/HarmonyOS 内置 Pi 运行时，支持 24 个工具、逐次审批、Markdown 渲染、会话历史、模型与工具管理。[对话与输入体验](docs/AGENT_PAGE_UX.md#34-输入区) |

## 本地优先，不等于拒绝同步

默认情况下，任务保存在手机本地 SQLite：

- 新增、完成、改期、搜索和提醒不依赖网络请求；
- 服务器连接失败时，本地编辑仍然可用；
- 同步使用 revision/cursor 和幂等 `mutationId`，不做无版本整包覆盖；
- 不同工作区在服务端隔离，会话令牌只保存哈希；
- 外部日历是独立领域，只读展示，不修改任务数据。

需要多端同步时，服务端保存账号、工作区、任务和同步游标；Android 使用 Keystore，HarmonyOS 使用 Asset Store 保存模型 API Key 和会话凭据。服务端只保存令牌哈希，不保存明文令牌。

## 技术架构

```text
Android / HarmonyOS
  ├─ 本地 SQLite（离线事实源）
  ├─ 本地提醒 / 桌面卡片
  └─ HTTP revision 同步
          │
          ▼
     清辉服务端
      ├─ 账号、会话、工作区隔离
      ├─ 任务 / 清单 / 分类 / 标签 / 筛选器
      ├─ 外部日历连接器（ICS / CalDAV）
      └─ 管理后台（只读运行监控）
          ▲
          │ HTTP API / 设备登录
       CLI / Agent Skill
```

- `app/`：Kotlin + Jetpack Compose Android 客户端，`minSdk 26`。
- `harmony/`：ArkTS + ArkUI Stage 模型 HarmonyOS 客户端。
- `server/`：Go + GORM 多用户服务端，支持 SQLite / MySQL。
- `tools/qinghui-cli/`：Go + Cobra 命令行，面向脚本和 Agent。
- `tools/agent-runtime/`：两端共用的 Pi Agent 运行时。
- `web/admin/`：React + TypeScript 管理后台，构建产物嵌入 Go 服务端。
- `ios/`：SwiftUI 客户端，开发中，尚不可交付。

## 自己部署服务端

只有需要多设备同步、账号或 Agent 操作时才需要部署：

```bash
cd server
cp .env.example .env
# 修改 MYSQL_PASSWORD、MYSQL_ROOT_PASSWORD 和 QINGHUI_SECRET_KEY
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

首个注册账号成为实例管理员。生产环境请使用 HTTPS、关闭不需要的自助注册，并检查管理后台和反向代理。

服务端部署、备份和 CLI 发布流程分别见：

- [服务端说明](server/README.md)
- [API](docs/API.md)
- [用户系统](docs/USER_SYSTEM.md)
- [管理后台](docs/ADMIN_CONSOLE.md)
- [Agent 发布 Runbook](docs/AGENT_RELEASE_RUNBOOK.md)

## 项目状态

开发入口见[核心写路径](docs/ARCHITECTURE.md#4-核心写路径)和[DeepSeek Flash 执行队列](docs/ROADMAP.md#deepseek-flash-执行队列)，验证范围见[交付记录](docs/DELIVERY.md)。下表列出发布版本。

| 组件 | 技术 | 状态 |
| --- | --- | --- |
| Android | Kotlin、Jetpack Compose、SQLite | 1.11.0（59），GitHub Release 正式签名包 |
| HarmonyOS | ArkTS、ArkUI、Stage 模型 | 1.11.0（27），源码构建，未随 Release 分发 |
| 清辉服务端 | Go、GORM、MySQL / SQLite | 可自托管 |
| 管理后台 | React、Go `embed` | 只读运行监控 |
| CLI / Skill | Go、Cobra | 0.3.3 |
| iOS | SwiftUI | 开发中，尚不可交付 |

Android 是默认行为参照，HarmonyOS 按同一组用户可见结果逐批对齐；两端差异只在明确记录的平台机制内保留。iOS 未完成前不作为可交付客户端。

## 开发

从 [AGENTS.md](AGENTS.md) 按任务选读。可用 `python3 tools/agent_context.py --help` 定位生产符号、队列条目和文档小节。详细技术约束见[开发细则](docs/AGENT_REFERENCE.md)。

`main` 是唯一主干。实现任务使用独立 worktree：

```bash
python3 tools/agent_worktree.py start "fix/<slug>"
cd "../worktree/qinghui-tasks/<slug>"
python3 tools/agent_worktree.py check
```

常用构建与测试：

```bash
./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug
(cd server && go test ./... && go vet ./...)
(cd tools/qinghui-cli && go test ./... && go vet ./...)
(cd web/admin && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test)
```

功能先合入 `main`；发版时从最新 `main` 创建短生命周期 `release/x.y.z`，只放版本号、更新日志、交付记录和发版阻塞修复。具体步骤见 [发版规范](docs/RELEASING.md)。

默认不运行真机或模拟器。设备检查只在需求方当轮明确要求时执行；自动化测试通过不等于已完成设备验收。

## 设计文档

- [设计手册](design/ui-guide.html) · [PDF](design/清辉清单界面设计手册.pdf) · [可操作布局稿](design/layout-preview-v2.html)
- [页面目录](docs/ui/PAGE_CATALOG.md) · [双端界面基础](docs/UI_FOUNDATION.md) · [新页面设计与组件选用](docs/UI_BUILD_GUIDE.md)
- [跨端组件契约](docs/CROSS_PLATFORM_UI.md) · [组件组合](design/parity/ANATOMY.md)
- [产品目标](docs/PRODUCT.md) · [路线图](docs/ROADMAP.md) · [交付记录](docs/DELIVERY.md)
- [同步集成](docs/SYNC_INTEGRATION.md) · [性能说明](docs/PERFORMANCE.md)

## 贡献与安全

欢迎提交 Issue 和 Pull Request。改动公共组件、数据模型、同步协议或 Agent 工具前，请先在 Issue 中说明用户场景、受影响入口和兼容性影响。

安全问题请使用 GitHub 的私密漏洞报告，详见 [SECURITY.md](SECURITY.md)。

项目代码采用 [MIT License](LICENSE)。第三方组件、平台 SDK 和图标遵循各自许可证，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

本仓库不包含滴答清单 APK、商标、截图或专有素材；品牌、图标和界面实现均独立。
