<p align="center">
  <img src="harmony/entry/src/main/resources/base/media/app_icon.svg" width="88" alt="清辉清单图标">
</p>

<h1 align="center">清辉清单</h1>

<p align="center">
  <strong>先在本机运行、需要时再由你自己托管同步服务的待办与日历应用</strong><br>
  Android · HarmonyOS · 可选 Go 服务端 · CLI / Agent
</p>

<p align="center">
  <a href="https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.3">CLI 0.3.3</a>
  ·
  <a href="LICENSE">MIT License</a>
  ·
  <a href="SECURITY.md">安全报告</a>
  ·
  <a href="docs/ROADMAP.md">路线图</a>
</p>

清辉清单是一款任务与日历应用：把要做的事、日期时间和提醒放在一起，
让你知道今天该做什么、接下来要做什么。数据先保存在手机上，不注册也能使用；
需要多设备或 Agent 共用同一份任务时，再部署可选的服务端。

## 一个具体例子

在手机上输入：

```text
明天下午三点交周报 @工作 #周报 !高 提前30分钟
```

清辉清单会：

1. 识别日期、时间和提醒提前量；
2. 把任务放进“工作”清单，加上“周报”标签，设为高优先级；
3. 让它在“未来 7 天”和对应日期的日历中出现；
4. 在合适的时间提醒你；完成后可以从列表移除，也可以撤销。

这描述的就是产品本身。下面的服务端、管理后台和 CLI 都是围绕这条任务流提供的
可选能力，不是另一个产品。

## 你适合怎么用

| 你的需求 | 需要什么 | 你得到什么 |
| --- | --- | --- |
| 只在一个手机上记任务 | Android 或 HarmonyOS 客户端 | 离线任务、提醒和日历；不需要账号或服务器 |
| 手机和电脑/另一台手机共用任务 | 自己部署清辉服务端，并在客户端登录 | 同一工作区的增量同步、版本冲突保留和账号隔离 |
| 用脚本或 Agent 管理日程 | 清辉服务端 + `qinghui` CLI / Skill | 在终端创建、查询、完成和移动任务；支持 JSON 和幂等请求 |
| 运营自己的服务实例 | 服务端 + 管理后台 | 查看注册趋势、用户、任务量、CLI 调用和运行指标 |

## 服务端、管理端和 CLI 分别是什么

- **清辉服务端**：可选的多端协作层。它保存账号和会话，隔离不同工作区，
  处理 revision 增量同步、冲突和外部日历订阅。它不替代手机端界面；服务端宕机时，
  手机仍可继续离线工作。
- **管理后台**：给部署实例的人看的运行面板，位于 `/admin`。它展示注册趋势、
  用户、任务量、CLI 调用、成功率和耗时，当前是**只读监控**，不是普通用户管理任务的页面。
- **CLI / Skill**：给终端和 Agent 使用的入口。`qinghui` CLI 不维护本地任务库，
  必须连接服务端；它适合脚本、自动化助手和“让 Agent 帮我记一件事”的场景。

## 主要能力

| 模块 | 能力 |
| --- | --- |
| 任务与收集 | 收集箱、今天、未来 7 天、清单、分类、标签、父子任务、检查项和软删除 |
| 历史与回收站 | 最近删除直接移除或恢复，保留时间可选 7/30/90 天或永久，移除后短暂撤销 |
| 任务详情 | 标题、描述、日期时间、截止日、多提醒、重复规则、网页链接和看板状态 |
| 快速录入 | 中文日期时间、`#标签`、`@清单`、`!高/!p1` 和“提前 30 分钟” |
| 日历 | 列表、年、月、周、3 日和日视图；月历跟手翻页、跨日任务和时间段创建；可显示农历、节气、节日与休/班 |
| 矩阵 | 按紧急度和重要度分四象限，整卡打开任务，不在矩阵里误触完成 |
| 重复任务 | 日、周、月、年和农历每年规则按查询窗口动态投影，可单独完成、跳过或编辑本次 |
| 多端同步 | 账号、工作区、revision 拉取/推送、冲突保留和 mutation 幂等 |
| 外部日历 | ICS / WebCal 与 CalDAV 只读订阅；日程不进入任务统计和完成状态 |
| 桌面与通知 | Android 今日、周历、快速添加入口；通知完成和延后动作 |
| 清辉助手 | Android/HarmonyOS 内置 Pi 运行时；24 个工具、逐次审批、Markdown 渲染、会话历史/重命名/删除、模型与工具管理 |
| 备份与兼容 | 本地 JSON、S3 兼容存储与 HTTP 增量同步 |

## 项目状态

| 组件 | 技术 | 当前状态 |
| --- | --- | --- |
| Android | Kotlin、Jetpack Compose、SQLite | 最新发布 1.10.0（58）；main 候选 1.11.0（59） |
| HarmonyOS | ArkTS、ArkUI、Stage 模型 | 最新发布 1.10.0（26）；main 候选 1.11.0（27） |
| 清辉服务端 | Go、GORM、MySQL / SQLite | 可自托管 |
| 管理后台 | React、Go `embed` | 只读运行监控 |
| CLI / Skill | Go、Cobra | 0.3.3，应用 1.11.0 发布时附带；main 为 0.3.3-dev |
| iOS | SwiftUI | 开发中，尚不可交付 |

目前还没有面向普通用户的应用商店安装包。Android 和 HarmonyOS 客户端可以从源码
构建；CLI 有现成的 Release 构建。Android 正式包使用 release keystore 签名，最新已发布
版本是 1.10.0（58）；main 上的 1.11.0（59）是发布冻结中的候选验收包。

## 快速开始

### 只使用手机端

构建 Android 调试包：

```bash
./gradlew :app:assembleDebug
```

输出在 `app/build/outputs/apk/debug/app-debug.apk`。`local.properties` 需要指向
本机 Android SDK，不会提交到 Git。HarmonyOS 的构建、签名和安装见
[HarmonyOS 环境](docs/HARMONYOS_SETUP.md) 与 [构建说明](docs/harmony/BUILD.md)。

### 部署服务端

只有需要多设备同步、账号或 CLI/Agent 时才需要部署：

```bash
cd server
cp .env.example .env
# 修改 MYSQL_PASSWORD、MYSQL_ROOT_PASSWORD 和 QINGHUI_SECRET_KEY
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

首个注册账号成为实例管理员。生产环境请使用 HTTPS、关闭不需要的自助注册，
并在部署后检查管理后台和反向代理。详细说明见 [服务端说明](server/README.md)、
[API](docs/API.md) 和 [管理后台](docs/ADMIN_CONSOLE.md)。

### 使用 CLI / Agent

CLI 和 Codex Skill 可以从
[GitHub Release](https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.3)
下载，不需要拉源码编译。它连接服务端，通过设备登录获取会话：

```bash
qinghui auth login begin --server https://tasks.example.com --json
```

完整的安装、登录、任务命令和 Agent 约定见
[CLI 说明](tools/qinghui-cli/README.md#安装发布版) 与
[qinghui-tasks Skill](.agents/skills/qinghui-tasks/SKILL.md)。

## 技术架构

```text
Android / HarmonyOS
  本地 SQLite
       │  登录、增量同步
       ▼
  清辉服务端 ────── 外部日历连接器（ICS / CalDAV）
       ▲
       │  HTTP API、设备登录
  CLI / Agent Skill

管理后台 ── 读取服务端的账号、审计和运行指标
```

手机端是本地优先的离线客户端；服务端是多端协作层；管理后台是实例运维界面；
CLI 是服务端面向终端和 Agent 的入口。更多实现细节见
[架构说明](docs/ARCHITECTURE.md)、[数据模型](docs/DATA_MODEL.md) 和
[用户系统](docs/USER_SYSTEM.md)。

## 当前限制

- Android 是默认行为参照，HarmonyOS 仍在逐批对齐；设备验收按需求方安排执行。
- HarmonyOS 代理提醒需要平台审批，当前模拟器无法代表真实通知交付。
- iOS 工程存在，但还不能作为可交付客户端。
- 外部日历已用隔离服务验收，真实第三方 CalDAV/ICS 服务仍需按环境核对。
- 本仓库不包含滴答清单 APK、商标、图标、截图或专有素材。

## 设计、文档与贡献

- [设计手册](design/ui-guide.html) · [PDF](design/清辉清单界面设计手册.pdf) · [可操作布局稿](design/layout-preview-v2.html)
- [产品目标](docs/PRODUCT.md) · [路线图](docs/ROADMAP.md) · [交付记录](docs/DELIVERY.md)
- [发版规范](docs/RELEASING.md) · [更新日志模板](docs/releases/TEMPLATE.md)
- [双端界面基础](docs/UI_FOUNDATION.md) · [新页面设计与组件选用](docs/UI_BUILD_GUIDE.md)
- [同步集成](docs/SYNC_INTEGRATION.md) · [性能说明](docs/PERFORMANCE.md)

项目使用 `main` 作为唯一主干。主检出仅用于合并和发布，不用于实现；开始实现前用
`python3 tools/agent_worktree.py start "<branch>"` 创建独立 worktree，再阅读
[分支流程](docs/BRANCHING.md) 和仓库级 [开发约定](AGENTS.md)。默认不运行真机或模拟器，
设备检查只在需求方当轮明确要求时执行。常用检查：

功能先合入 `main`。发版冻结时从最新 `main` 创建短生命周期 `release/x.y.z`，只做版本、
更新日志和发版阻塞修复；具体步骤见[发版规范](docs/RELEASING.md)。

```bash
./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug
(cd server && go test ./... && go vet ./...)
(cd tools/qinghui-cli && go test ./... && go vet ./...)
(cd web/admin && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test)
```

以上是批次收口门禁；同一构建输入已有通过结果时不重复跑，合并或变基带入新输入时才补跑。
判定见 [开发约定第 5.1 节](AGENTS.md#51-重跑判定)。

欢迎提交 Issue 和 Pull Request。改动公共组件、数据模型或同步协议前，请先在
Issue 中说明用户场景和兼容性影响。

## 安全与许可

安全问题请使用 GitHub 的私密漏洞报告，详见 [SECURITY.md](SECURITY.md)。

项目代码采用 [MIT License](LICENSE)。第三方组件、平台 SDK 和图标继续遵循各自
许可证，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
