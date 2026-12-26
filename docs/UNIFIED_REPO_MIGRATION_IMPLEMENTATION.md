# 清辉清单统一仓库迁移与文件夹跨端同步实施文档

- 状态：待评审
- 日期：2026-12-27
- 产品需求：[统一仓库迁移与文件夹跨端同步 PRD](UNIFIED_REPO_MIGRATION_PRD.md)
- Flutter 基线：`qinghui-task` 的 `main` `5fa87fe5`（官方 Flutter `3.50.3` / Dart `3.14.3`；鸿蒙 CPF `3.44.9+ohos-1.0.0`）
- 旧仓库基线：`qinghui-tasks` 的本地 `main` `b8104e03`；GitHub `origin/main` `10f2e952`
- 本机工具实测：Go `1.27.4`、Node `26.13.1`、Python `3.9.6`；`pnpm` 当前不在 PATH，Node 26 也不提供 Corepack；装依赖用 `npm install -g pnpm@11.25.0`（与 Dockerfile 一致）或 `npx --yes pnpm@11.25.0`
- 硬约束：本阶段只写文档；未经主人授权不推送、不建 tag、不改 `main`、不合并、不调整 GitHub 设置；不升级 Flutter/CPF 工具链

本文是实现依据。合并仓库前先按本实施文档完成树迁移与全套校验；文件夹同步作为第二笔独立 PR，在统一仓库内实现并验收。

## 1. 方案摘要

1. **Git 历史**：先把旧仓库本地领先的 19 个提交快进推到 GitHub，再给旧 `main` 打归档分支与 tag；把 Flutter 仓库作为不相关历史的第二父提交合入旧 `main`，树解析为统一仓库；不 force push、不绕分支保护。
2. **模块搬运**：Flutter 工程继续占仓库根；旧仓的 `server/`、`web/admin/`、`tools/qinghui-cli/`、`tools/sync-contract-runner/`、`.agents/skills/qinghui-tasks/`、部署与文档按原相对路径迁入；旧原生客户端与旧原生测试资产只留在归档分支。
3. **统一验证**：Go 服务端、CLI、同步契约、管理后台、Agent Runtime 与 Flutter 全部可构建、可测试；CI 增加对应任务；本地保留 Flutter `./scripts/check.sh` 快速门禁并增加整套校验入口。
4. **未合入导入导出分支**：不整包迁入，归档保存；只从 `fix/import-export-recovery` 手工移植文件夹同步协议切片（该改动被包在 40437fea 的大提交里，不能直接 cherry-pick）。
5. **文件夹跨端同步**：服务端新增 `projectFolder` 组织器实体、`project` 的 `folderId`/`sort`、能力协商与 `/v1/metadata` 能力声明；Flutter 复用现有 `project_folders`、`projects.folder_dirty`、`organizer_outbox`、`sync_conflicts` 与既有项目合并代码，补入队、推送顺序、应用、冲突、补传与旧服务端降级。

## 2. 迁移前归档（需主人授权后执行）

以下命令只可在主人明确批准后执行；执行前确认两个本地仓库工作区干净、备份未提交改动。

命令中的目录用环境变量表示，避免把本机绝对路径写进文档触发隐私门禁：

```sh
OLD_REPO="$HOME/code/qinghui-tasks"
FLUTTER_REPO="$HOME/code/flutter/qinghui-task"
UNIFY_DIR="/tmp/qinghui-unify"
```

### 2.1 推送旧仓库本地领先提交并归档

```sh
# 1) 旧仓库本地 main 领先 origin/main 19 个提交：普通快进推送即可，不使用 --force
git -C "$OLD_REPO" push origin main
gh api repos/aaqinghui/qinghui-tasks/commits/main --jq .sha   # 期望 b8104e03ee8ba542dc3d76752cb8d259f1b7812a

# 2) 归档旧原生 main（分支与 tag 都保留，便于长期追溯）
git -C "$OLD_REPO" branch archive/legacy-native-1.11.0 b8104e03
git -C "$OLD_REPO" tag -a legacy-native-1.11.0 b8104e03 \
  -m "Last native Android/HarmonyOS main before Flutter repository unification"

# 3) 未合入的导入导出 / Markdown 契约分支只归档，不并入统一 main
git -C "$OLD_REPO" branch archive/server-contracts aaqinghui/server-contracts
git -C "$OLD_REPO" branch archive/import-export-recovery fix/import-export-recovery

git -C "$OLD_REPO" push origin \
  archive/legacy-native-1.11.0 legacy-native-1.11.0 \
  archive/server-contracts archive/import-export-recovery
```

验收：`gh api repos/aaqinghui/qinghui-tasks/releases --jq '.[].tag_name'` 仍是原有 6 个 Release；Issue #3 仍 open；`main` 保护设置未变。

### 2.2 在临时克隆中合并两套历史

不要直接改当前 Flutter 或旧仓库工作区，也不要动其他活跃 worktree。新建临时克隆：

```sh
git clone https://github.com/aaqinghui/qinghui-tasks.git "$UNIFY_DIR"
cd "$UNIFY_DIR"

# 把本地 Flutter main 抓成一条独立远端历史（不改变 Flutter 仓库）
# 前提：评审通过的文档分支已先合入 Flutter main，或显式把文档提交纳入抓取范围
git fetch "$FLUTTER_REPO" main:refs/heads/flutter-main

git switch -c chore/unify-flutter main
git merge --allow-unrelated-histories --no-commit flutter-main
```

此时工作区会同时出现旧仓与 Flutter 仓的同名路径（`ios/`、`docs/`、`tools/`、`README.md` 等），按第 3 节的目录搬运清单解析冲突；合并提交保持第一父为旧 `main`、第二父为 `flutter-main`（`git show --no-patch --format='%P'` 应看到两个父提交）。

提交信息示例：`chore(repo): unify Flutter client with server, CLI and admin`。推送该分支并通过 PR 合入 `main`（启用保护时不能直接 push `main`）。

PR 必须选择 **Create a merge commit**，不得使用 Squash 或 Rebase（本仓三种方式都开启，选错会丢掉 Flutter 的 182 个提交历史）。合并后验证：

```sh
git fetch origin main
git merge-base --is-ancestor b8104e03 origin/main
git merge-base --is-ancestor 5fa87fe5 origin/main   # 或文档合并后的 Flutter main 基线
git show --no-patch --format='%P' "$(git rev-parse origin/main)"  # 应有两个父提交
```

### 2.3 回滚

- 合并前：删除远端临时分支即可，两仓库与 Release 不受影响。
- 合并后：`git revert -m 1 <merge-sha>` 生成反向提交即可回到旧 `main` 树；不要 force push 或改写 `main`。

## 3. 目标树与逐模块搬运

### 3.1 从旧 `main` 取入（保持旧相对路径）

| 旧路径 | 新位置 | 说明 |
| --- | --- | --- |
| `server/` | `server/` | Go 服务端全部源码、迁移、测试、`docker-compose.yml`、`.env.example`、`README.md`、`internal/adminui/dist/.gitkeep` |
| `web/admin/` | `web/admin/` | React/Vite 管理后台源码、`pnpm-lock.yaml`、单测与 Playwright 配置；`node_modules/`、`dist/` 不入库 |
| `tools/qinghui-cli/` | `tools/qinghui-cli/` | 独立 Go CLI（版本 0.3.3）与 README |
| `tools/sync-contract-runner/` | `tools/sync-contract-runner/` | 真实 HTTP + SQLite 同步契约执行器 |
| `tools/testdata/sync-contract/` | `tools/testdata/sync-contract/` | `sync-contract-runner` 的默认契约 `v1.json`；缺它 `go test` 无法加载契约 |
| `tools/external-calendar-e2e-server/`、`tools/caldav-e2e-server/` | 同路径 | 服务端/外部日历测试夹具 |
| `.agents/skills/qinghui-tasks/` | 同路径 | 对外 AI Skill（`SKILL.md`、`agents/openai.yaml`）；与 Flutter 内部三个技能并存 |
| `Dockerfile`、`.dockerignore` | 根 | 构建 `web/admin` 并嵌入 `server/internal/adminui/dist` |
| `SECURITY.md` | 根 | 安全报告入口 |
| `harmony/scripts/install-device-hap.sh` | `scripts/install-device-hap.sh` | Flutter 打包脚本当前引用的 HAP 安装助手（见 3.4） |
| `docs/ADMIN_CONSOLE.md`、`docs/USER_SYSTEM.md`、`docs/API.md`、`docs/SYNC_INTEGRATION.md`、`docs/agent-tools.schema.json`、`docs/AGENT_RELEASE_RUNBOOK.md`、`docs/RELEASING.md`、`docs/releases/*` | 同路径 | 统一仓后作为现行文档；旧 `docs/reference/legacy/` 的副本保留为历史参考并注明已被替代 |
| 旧 `.github/workflows/build.yml` 中 `data-contracts`、`cli-skill` 的职责 | 新 `.github/workflows/` | 重写进统一 CI（见 3.5）；不复制旧 `android` job |

不迁入旧 `.github/workflows/device-tests.yml`、`AGENTS.md`（采用 Flutter 版并扩写）、`design/`（Flutter 版更新）、`tools/agent-runtime/`（Flutter 版 12-26 更新）、`tools/agent_worktree.py`（采用 Flutter 版）。

### 3.2 保留 Flutter 现有（冲突时以 Flutter 为准）

`lib/`、`android/`、`ios/`、`ohos/`、`assets/`、`test/`、`tool/`、`scripts/`、`design/`、`docs/`（Flutter 现有全部文件）、`pubspec.yaml`、`pubspec.lock`、`pubspec.lock.ohos`、`analysis_options.yaml`、`MIGRATION_PLAN.md`、`LICENSE`、`AGENTS.md`、`.gitignore`、`.agents/skills/qinghui-flutter-implementation|qinghui-review-gate|qinghui-ui-parity/`、`.codex/config.toml`。

### 3.3 不进入统一 `main`（留在旧归档分支）

`app/`、`harmony/`、旧 `ios/`、`build.gradle.kts`、`settings.gradle.kts`、`gradle/`、`gradlew`、`gradlew.bat`、`gradle.properties`、`prototype/`、`test-baselines/`、`docs/android/`、`docs/harmony/`、`docs/archive/`、绑定旧原生的 `tools/*.py`/`*.sh`、`tools/android-device-tests/`、`tools/agent_context.py`、`tools/test_agent_*.py`、`tools/check_qinghui_hook.py`、`tools/testdata/behavior-vectors/`、`.codex/hooks.json`、`.codex/hooks/qinghui_observe.py`、`skills-lock.json`、`server/internal/adminui/dist` 的构建产物。

`docs/reference/legacy/` 继续保留 Flutter 已迁入的产品/数据/接口/页面目录/Agent 工具契约副本；新迁入的 `docs/API.md`、`docs/SYNC_INTEGRATION.md`、`docs/agent-tools.schema.json` 作为现行版本入口。

### 3.4 跨仓引用与脚本修正

1. `scripts/package-flutter.sh` 第 470 行左右当前打印 `$HOME/code/qinghui-tasks/harmony/scripts/install-device-hap.sh`；迁入 `scripts/install-device-hap.sh` 后改为引用仓内路径（`"$ROOT/scripts/install-device-hap.sh"`），不再依赖旧仓目录。
2. `THIRD_PARTY_NOTICES.md`：合并旧仓的 Go/CLI/管理后台依赖说明与 Flutter 现有清单；把“运行包来自旧仓库提交”的表述更新为仓内 `tools/agent-runtime/` 来源，保留 Pi 上游许可信息。
3. `.gitignore` 增补（Flutter 已有部分项）：
   - `/server/data/`、`/server/bin/`、`/server/internal/adminui/dist/*`、`!/server/internal/adminui/dist/.gitkeep`
   - `/web/admin/node_modules/`、`/web/admin/dist/`、`/web/admin/playwright-report/`、`/web/admin/test-results/`
   - `/tools/qinghui-cli/bin/`、`/tools/external-calendar-e2e-server/external-calendar-e2e-server`
   - `__pycache__/`、`*.py[cod]`、`/build/sync-contract/`
   - 确保 `.env` / `.env.*` 被忽略，同时 `!.env.example` 让 `server/.env.example` 入库（`server/.env.example` 已存在则无需新增）。
4. `.dockerignore`：保留 `web/admin/node_modules`、`web/admin/dist`、`server/data`、`.env` 等；由于构建上下文仍以仓库根为准，COPY 路径无需修改；可追加忽略 `lib/`、`android/`、`ios/`、`ohos/`、`test/`、`tool/`、`docs/` 以减小上下文，但不得忽略 `web/admin`、`server`、`tools`。
5. `tools/sync-contract-runner/contract_test.go` 的 `-report` 默认值当前是 `../../docs/android/evidence/sync-contract/report.json`，会改写被跟踪文件且迁移后该目录不存在；改为 `../../build/sync-contract/report.json`（已被 `.gitignore` 忽略），不再写入旧 `docs/android/evidence`；CI 继续显式传 `-report "$RUNNER_TEMP/sync-contract.json"`。
6. 统一 `README.md`：以旧仓产品 README 的能力/下载/部署章节 + Flutter README 的三端开发章节合并；保留 6 个旧 Release 与 CLI 安装说明的链接；把“现有自托管 Go 服务”改为仓内 `server/` 链接；顶部图标改用 Flutter 现有资产（不引用已归档的 `harmony/entry/.../app_icon.svg`）；旧 `docs/harmony/BUILD.md`、`docs/ARCHITECTURE.md`、`docs/DELIVERY.md` 链接分别改为 Flutter 对应文档/归档说明。
7. `AGENTS.md`：保留 Flutter-only 规则与现有门禁，增加“服务端/CLI/Web 模块”小节（改动路由、`go test/vet`、`pnpm`、`docker build`、`sync-contract-runner`、模板目录），并把“旧原生仓库仅作迁移历史资料”改为指向归档 tag/分支。
8. 迁移文档链接完整性：
   - `docs/ADMIN_CONSOLE.md`、`docs/USER_SYSTEM.md`、`docs/API.md`、`docs/SYNC_INTEGRATION.md`、`docs/AGENT_RELEASE_RUNBOOK.md`、`docs/RELEASING.md` 中指向旧原生仓库/旧 `harmony`、`app` 路径的步骤：删除或改为归档说明；Flutter 发布以本仓 `scripts/package-flutter.sh` 为准。
   - `docs/API.md`、`docs/SYNC_INTEGRATION.md`、`docs/AGENT_RELEASE_RUNBOOK.md` 对 `docs/DATA_MODEL.md` 的引用改指 `docs/reference/legacy/DATA_MODEL.md`；旧 `docs/adr/0002-personal-planning.md` 复制到 `docs/reference/legacy/adr/0002-personal-planning.md`（避免与 Flutter 现有 ADR 0002 编号冲突）并更新引用。
   - **不复制含本机路径或大量失效旧链接的旧文档全文**（`docs/DELIVERY.md`、`docs/LUNAR_CALENDAR.md`、`docs/archive/**`）。`docs/AGENT_RELEASE_RUNBOOK.md` 与 `docs/RELEASING.md` 中对 `docs/DELIVERY.md` 的引用改为 `docs/MIGRATION_STATUS.md`/`docs/releases/*` 或归档 tag 链接；`docs/releases/v1.11.0.md` 对 `docs/LUNAR_CALENDAR.md` 改为归档 tag 链接；`docs/ADMIN_CONSOLE.md` 的 `archive/README.md` 链接改为归档说明。若确需复制其他旧文档，复制前必须运行与 `scripts/check_privacy.sh` 相同的正则扫描并脱敏，顶部注明“历史归档，链接冻结”，合并前再跑 `./scripts/check_privacy.sh`。
   - `docs/releases/v1.11.0.md` 中指向 `../harmony/BUILD.md` 的链接改为归档 tag 说明或旧原生归档分支链接；其余发布说明保持历史内容不变。
   - 迁移后执行一次现行文档链接/旧路径扫描，排除保留为历史/验收证据的目录，确认剩余命中只是已标注的归档说明：
     `rg -n 'harmony/|docs/android/|docs/harmony/|app/src' README.md docs design/parity -g '!docs/reference/legacy/**' -g '!docs/acceptance/**' -g '!docs/history/**' -g '!docs/UNIFIED_REPO_MIGRATION_*' -g '!docs/FLUTTER_FEEDBACK_*.md' -g '!docs/FLUTTER_EXPERIENCE_PLAN.md' -g '!docs/REVIEW_FINDINGS.md' -g '!design/parity/native-visual-baseline.json'`

### 3.5 统一 CI

保留 `.github/workflows/ci.yml` 的 `quality` 与 `android-debug` 两个任务；新增：

| 任务 | 运行器 | 命令 |
| --- | --- | --- |
| `server` | ubuntu-latest，Go 1.25（`go-version-file: server/go.mod`） | `cd server && go test -count=1 ./... && go vet ./...`；`cd tools/sync-contract-runner && go test -count=1 ./... -report "$RUNNER_TEMP/sync-contract.json"` |
| `cli` | ubuntu-latest，Go（`go-version-file: tools/qinghui-cli/go.mod`） | `cd tools/qinghui-cli && go test -count=1 ./... && go vet ./...` |
| `admin` | ubuntu-latest，Node 26；`npm install -g pnpm@11.25.0`（Node 26 不带 Corepack） | `cd web/admin && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build:embed` |
| `agent-runtime` | 已由 `quality` 中的 `./scripts/check.sh` 覆盖（`npm test` + 构建）；如单独拆 job，Node 26 | 不重复跑重复耗时任务即可 |

另新增 `.github/workflows/release-cli.yml`（或把旧 `build.yml` 的 `cli-skill` 任务移植进来），触发 `tags: ["qinghui-cli-v*"]` 与 `workflow_dispatch`：Go `go test ./...`、`go vet ./...`、按旧脚本构建四平台 CLI 与 Skill 包、校验 `docs/releases/${TAG}.md`、`gh release create`。不移植旧 `android` 发布任务与旧 `device-tests.yml`。

## 4. 服务端文件夹同步切片（第二笔 PR）

### 4.1 协议契约

所有请求使用既有 Bearer Token 与 `X-Device-Id`。能力头：

```http
X-Qinghui-Capabilities: project-folder-sync
```

能力声明（纯增量），`GET /v1/metadata` 响应新增：

```json
{ "capabilities": ["project-folder-sync"] }
```

#### 4.1.1 文件夹文档

`PUT /v1/organizer/projectFolder/{id}`（沿用 `organizerWrite` 信封）：

```json
{
  "mutationId": "uuid",
  "baseVersion": 0,
  "updatedAt": 1790000000000,
  "updatedBy": "device-id",
  "data": {
    "name": "工作",
    "icon": "📂",
    "parentId": null,
    "sort": 10,
    "collapsed": false,
    "deleted": false
  }
}
```

- 响应：`{ "revision": n, "entity": { "kind": "projectFolder", "id": "<id>", "version": 1, "modifiedAt": 1790000000000, "data": {...} } }`。
- 仅当请求带能力头 `project-folder-sync` 时允许写入；缺少时返回 400 `VALIDATION`（`project-folder-sync capability is required`）。旧原生客户端不会调用该 kind，因此无影响。
- `name` 去空白后 1–120 个字符且无控制字符；`icon` ≤16 个字符；`sort` ≥0；`parentId` 为 null 或合法 ID；父级必须存在且未删除、不能形成环；`deleted=true` 时跳过父级/环校验（仍校验 name/icon/sort）。
- 版本冲突、`mutationId` 重放与同 ID 不同意图拒绝沿用组织器现有 `OrganizerReceipt`/409 逻辑，不新造 receipt 表。
- **删除级联由服务端在同一事务内完成**：当 `projectFolder` 从“未删除”转为 `deleted=true` 时，服务端在同一事务内把 `workspace_id=? AND parent_id=? AND deleted_at IS NULL` 的子文件夹改为根（`parent_id=NULL`、`version+1`、`updated_at=now`）、把 `workspace_id=? AND folder_id=? AND deleted_at IS NULL` 的项目清空归属（`folder_id=NULL`、`version+1`、`updated_at=now`），并为每个受影响子文件夹（`entity_type=projectFolder`）与项目（`entity_type=project`、快照含新版本与 `folderId:null`）各追加一条 `SyncChange`、推进 workspace revision。这样即使删除方设备从未见过并发设备创建的子文件夹/项目，也不会留下孤儿引用；客户端只把该文件夹本地软删并按虚拟根显示，不改子文件夹/项目/pending payload；直到删除被服务端接受或收到远端墓碑时，才在同一事务内调用 `applyFolderDeletionAccepted` 解绑本地引用并**只改写 `attempt_count=0` 的未发送子文件夹 organizer payload**（不改 `project_outbox`/已尝试行，不自行入队子项/项目修复，避免重复推送 409）。

#### 4.1.2 增量下发

`GET /v1/organizer/changes`：

- 带能力头时，`entityTypes` 包含 `projectFolder`（连同既有 `project/tag/dayPlan/listTemplate/boardColumns`）；不带时完全不返回 `projectFolder`（旧原生客户端看不到未知实体）。
- 对 `project` 变更：响应补齐 `folderId` 与 `sort`（旧变更行缺字段时从当前项目行补齐）。旧 Android 使用 `org.json.JSONObject`、旧鸿蒙使用类型化 `JSON.parse`、旧 iOS 使用开放模型，均忽略未知字段；仍保留旧客户端回归测试确认其现有字段行为不变。
- 文件夹变更同样经 `SyncChange`（`entity_type = "projectFolder"`）记录，`organizerChanges` 将行转成 `organizerEntity{kind:"projectFolder"}` 返回。

#### 4.1.3 项目写接口

`POST /v1/projects`、`PATCH /v1/projects/{id}`：

- 请求新增可选字段 `folderId`（`null`/空串表示根，否则必须是未删除文件夹）与 `sort`（非负整数）；通过“字段是否存在”区分“未传”与“清空到根”。
- 响应 `project` 快照新增 `folderId`、`sort`；`version`/`modifiedAt` 等不变。
- 写回执 `ProjectWriteReceipt` 新增 `folder_id`、`sort_order`、`metadata_stored` 列以支持重放时返回原始结果；旧回执行 `metadata_stored=false` 时从当前项目行补读（对应 `project_write_receipts` 的 GORM AutoMigrate 增列）。
- 不移植未合入分支的 `deleted` 项目软删除、项目任务迁回收集箱、导入批次/来源、导入历史字段等逻辑。

#### 4.1.4 数据库

- `project_write_receipts` 新增 3 列（`folder_id` 可空 string(64)、`sort_order` 默认 0、`metadata_stored` 默认 false）；`project_folders` 表与既有列已存在，无需新建表。
- `Migrate` 的 `AutoMigrate` 自动补列；`schema_migrations` 可记录 `Version: 8`（说明性版本）。需新增测试：用 `main` 的 v7 SQLite 结构建库→升级迁移→旧项目/回执可读、可重放。

### 4.2 服务端改动文件

| 文件 | 改动 |
| --- | --- |
| `server/internal/httpapi/capabilities.go`（新增） | 仅实现 `project-folder-sync` 的解析与判定（`capabilitiesFromRequest`），**不**加入 `task-note-65536` 或长文本 426 门禁 |
| `server/internal/httpapi/organizer.go` | 增加 `projectFolder` 能力门禁、`loadOrganizer`/`saveOrganizer` 分支（读写 `store.ProjectFolder`）、环校验调用、删除 `projectFolder` 时的服务端级联（子文件夹回根、项目清空归属、逐项 `SyncChange`）、`organizerChanges` 的 `projectFolder` 按能力过滤与项目 `folderId`/`sort` 补齐（不按能力裁剪）、校验错误 400 |
| `server/internal/httpapi/organizer_data.go` | 增加 `organizerProjectFolder` 结构、`normalizeOrganizerData` 的 `projectFolder` 分支、`validateProjectFolderHierarchy`；不移植 dayPlan/listTemplate 的 `Deleted`/模板备注限制等导入导出配套 |
| `server/internal/httpapi/projects.go` | `projectWriteRequest` 增加 `folderId`/`sort`（含存在性标记）；`projectNameSnapshot` 返回 `folderId`/`sort`；`applyProjectWrite`/`persistProjectName` 持久化并校验、回执记录与重放；其余保持 `main` 行为 |
| `server/internal/store/models.go` | `ProjectWriteReceipt` 增加 `FolderID`、`SortOrder`、`MetadataStored` 字段；不加入 `ImportBatch`/`ImportSource`、`MutationReceipt.EntityType`、外部日程 `DescriptionFormat` |
| `server/internal/store/database.go` | `AutoMigrate` 已包含 `ProjectWriteReceipt`；可追加 `SchemaMigration{Version: 8}`；不加入导入表 |
| `server/internal/httpapi/metadata.go` | 返回体追加 `"capabilities": ["project-folder-sync"]`；既有文件夹列表字段不变 |
| 测试 | 新增 `folder_sync_test.go`（见 4.3）；更新现有 organizer/project 测试以覆盖新增快照字段 |

### 4.3 服务端测试清单

从 `fix/import-export-recovery` 的 `metadata_import_sync_test.go::TestProjectFolderAndProjectMetadataRoundTrip` 与 `sync-contract-runner/contract_features_test.go` 中抽取文件夹/能力相关断言，改写为独立、不依赖导入导出的测试：

1. 老客户端无能力头：`PUT /v1/organizer/projectFolder/x` → 400；`GET /v1/organizer/changes` 不含 `projectFolder`；`project` 行新增 `folderId`/`sort`（旧端忽略未知字段），原有字段与版本行为不变。
2. 有能力头：创建根文件夹、创建子文件夹、更新改名/图标/折叠/排序、删除（`deleted=true`）、恢复；响应 `kind/id/version/modifiedAt/data` 正确；`GET /v1/organizer/changes` 分页可见。
3. 非法：缺失父级、父级已删除、父子成环（A→B→A）、空名称、图标超 16、负数排序 → 400；数据库无部分写入。
4. 冲突：旧 `baseVersion` 改同一文件夹 → 409 `CONFLICT` 返回服务端实体；相同 `mutationId` 重放返回原结果，同 key 不同意图 → 409 `MUTATION_REUSED`。
5. 项目写：带 `folderId`/`sort` 创建、修改、清空到根（`folderId:null`）、传不存在/已删除文件夹 → 400；响应快照与后续 organizer/changes 一致；旧客户端不传时字段不变、版本行为不变；回执重放（含 `metadata_stored=false` 的旧行）正确。
6. 兼容：不带能力头的客户端项目读写原有字段与版本行为与 `main` 一致，仅新增忽略的 `folderId`/`sort`（回归原有 `api_test.go`、`organizer_test.go` 并更新快照字段期望）。
7. 删除级联：设备 A 删除含子文件夹 C 与项目 P 的文件夹 F（C/P 由设备 B 并发创建、A 从未见过）；A 推 F 墓碑后服务端在一条事务内把 C 置根（version+1）、把 P 的 `folderId` 清空（version+1），`GET /v1/organizer/changes` 含 C 的 `projectFolder` 变更与 P 的 project 变更，`/v1/metadata` 同步反映；后续恢复 C/P 不复活 F；重复推同一墓碑不重复级联（已删除状态为 no-op）。

同步契约：在 `tools/sync-contract-runner` 增加文件夹场景（本机 Flutter 同步客户端等价调用）：能力头缺失隐藏 vs 具备可见、文件夹创建→项目归入→第二客户端拉取→删除→不复活。默认报告路径改为 `build/sync-contract/report.json`，不再写入旧 `docs/android/evidence`，CI 用 `-report "$RUNNER_TEMP/sync-contract.json"`。

## 5. Flutter 客户端文件夹同步实现

### 5.1 复用现状（已核对）

- `lib/data/database/qh_database.dart`：schema v14 已有 `project_folders`（`id,parent_id,name,icon,sort_order,collapsed,version,updated_at,dirty,deleted_at`）、`projects.folder_id`、`projects.folder_dirty`、`organizer_outbox`、`sync_conflicts`、`sync_state`。本方案**不新增表/列、不提升 schema 版本**。
- `task_repository_catalog_commands.dart`：`_implSaveProjectFolder` 已递增 version 并置 `dirty=1`；`_implDeleteProjectFolder` 目前是硬删除且不递增版本；`_implToggleProjectFolderCollapsed` 不递增版本。
- `task_repository_project_commands.dart`：清单新建/更新已维护 `folderId`/`folderDirty`，但 `project_outbox` 的 payload 只有 `id/name/color/archived/mutationId/baseVersion/updatedAt`；仅改文件夹归属时不入队。
- `task_repository_organizer_documents.dart` / `sync_outbox.dart`：`organizerSyncKinds` 仅 `dayPlan/listTemplate/boardColumns/tag`；`_implPendingOrganizerMutations` 通用读取 `organizer_outbox`；`_applyRemoteOrganizerEntity` 只回写 `organizer_documents`。
- `task_repository_remote_metadata.dart` / `task_repository_sync_entity_rows.dart`：`_applyRemoteProjectMetadata` / `_applyRemoteProject` 已读取 `folderId`/`sort`，并用 `folder_dirty` 保护本地归属；`_applyRemoteFolder` 仅从 `/v1/metadata` 合并活跃文件夹，不处理墓碑。
- `lib/application/sync_controller.dart`：`_syncNow` 顺序为 metadata 拉取 → 任务拉取 → 组织器拉取 → 推送项目与任务 → 推送组织器 → 推送元数据 → 二次拉取；当前项目先于组织器推送。`_pullMetadata` 已解析 `categoryWrites`，可并列解析 `capabilities`。
- `lib/data/sync/qinghui_sync_client.dart`：`_get/_post/_put` 与 `_sendJson` 各自组装请求头，需统一注入能力头。
- `lib/features/settings/sync_page.dart`：冲突文案 switch 已有 `dayPlan/listTemplate/boardColumns` 三个组织器标签，需补 `projectFolder`。

### 5.2 数据与命令改动

1. **文件夹入队助手**（放在 `task_repository_catalog_commands.dart` 的私有方法）：
   - 统一构造服务端文档数据：`{name, icon, parentId: parentId.isEmpty ? null : parentId, sort: sortOrder, collapsed: collapsed, deleted: deleted}`。
   - 每次本地写操作在同一 SQLite 事务内：递增 `project_folders.version`、更新字段与 `updated_at`、置 `dirty=1`，并按以下规则维护 `organizer_outbox(kind='projectFolder')`（**同一文件夹最多一条已尝试/在途行 + 一条未发送 pending 行**）：
     - 已有 `state='pending'` 且 `attempt_count == 0`（尚未发送）的未发送行：只原地更新该行 payload 为最新文档（`base_version`/`mutation_id`/`created_at` 不变），不新增行；
     - 已有 `state='pending'` 且 `attempt_count > 0`（可能已发送/在途/上次超时未知）行：**不修改该行 payload/`mutation_id`/`base_version`**，另插入一条新的 pending 行（`mutation_id=uuid`，`base_version = 上一条 pending 的 base_version + 1` 仅作暂定链值，`attempt_count=0`）；若新 pending 尚未发送时再编辑，则按上一条原地更新它；推送顺序始终先发尝试过的旧行（同 `mutationId` 同 payload 幂等重试），旧行成功后由 `applyOrganizerPushSuccess` 按服务端实际 `entity.version` 重排剩余 pending 的 base（兼容服务端同内容 no-op 导致 version 不增），旧行 409 时同文档多行一起进冲突处理。
     - 已有 `state='conflict'` 行：不改 outbox、不新增 pending（保留 dirty；冲突解决时由 5.4.3 用最新本地文档重排）；
     - 无 pending/conflict：`base_version` = 若该文档此前有过任何 `organizer_outbox` 记录（done/conflict）则用“本次写入前的本地 `version`”，否则用 `0`（存量/备份未同步脏文件夹首次写入）；插入新 pending 行（`mutation_id=uuid`、`attempt_count=0`）。
   - `_implSaveProjectFolder`：名称 1–80 字、无控制字符；图标默认 `📂` 且 ≤16 字符；保留根级/嵌套重名与防环校验。构造目标文档与当前行比较（name/icon/parentId/sortOrder/collapsed/deleted=false 全等）——相同则直接返回当前行，不递增 version、不改 updated_at、不入队。
   - `_implToggleProjectFolderCollapsed`：值未变化直接返回（不入队）；变化时递增 version、更新 updated_at、置 dirty=1 并入队（折叠状态按服务端协议跨端同步）。
   - `_implDeleteProjectFolder`：**只把该文件夹置为删除并入队墓碑，不立即改子文件夹/清单/pending payload**：
     - 文件夹行置 `deleted_at=now, version+1, updated_at=now, dirty=1`，按上面的合并规则入队/原地改写为 `deleted=true` 文档（不物理删行）；
     - 不改任何子文件夹的 `parent_id`、不改项目的 `folder_id`、不改写 pending payload。被软删除文件夹的子文件夹/清单在读取/UI 分组时**按根级展示**（虚拟归属，不改存储），因此删除若 409 后用户选择“使用服务端”，只需恢复 F 行，子项/项目和 pending payload 完全没有被动过，归属自然保持原样。
   - **`applyFolderDeletionAccepted(folderId)`**（**仅在**删除墓碑已被服务端接受、或收到远端墓碑时调用；**不**在冲突“保留本地删除”时提前调用）：同一 SQLite 事务内——① 子文件夹 `parent_id=''`（不改 `updated_at`/version/dirty、不入队）；② 项目清 `folder_id=''`、`folder_dirty=0`（不改 `updated_at`/version、不入队）；③ **只**对 `organizer_outbox(kind='projectFolder', state='pending', attempt_count=0)` 的未发送 payload 把引用该文件夹的 `parentId` 改写为 `null`（不新增行、不改 `base_version`/`state`、不改 conflict 行）；**不改 `project_outbox` 的任何 payload，也不改 `attempt_count>0` 或 conflict 的 organizer 行**（已尝试行可能已有服务端 receipt，复用 `mutationId` 改 payload 会触发 `MUTATION_REUSED`；这些行重试时改由服务端 409 冲突/400 校验 `collapseOrganizerValidationFailure` 基于最新本地文档恢复）。服务端在删除事务中已完成级联并对受影响子项/项目 `version+1` 并生成 `SyncChange`；客户端随后按版本优先合并对齐版本。
   - **虚拟根引用**：列表读取 `listProjectFolders` 已过滤 `deleted_at IS NULL`，`findProjectFolder` 默认过滤已删除；项目/子文件夹分组、排序、筛选统计对指向已软删除（或暂不存在）文件夹的引用统一按根级展示（不改存储值）。编辑校验：`_implUpdateProject` 当 `folderId` 参数未变（或未传）且当前 `folder_id` 指向已软删除文件夹时允许保留该引用；仅当用户显式改选非空目标时校验目标存在且未删除。`_implSaveProjectFolder` 同理：保持原 `parent_id` 指向已软删除文件夹时允许通过（虚拟根），显式选择已软删除文件夹作新父级拒绝；`_implCreateProject`/新建文件夹不能选择已软删除文件夹。`backup_service.dart` 导出时把指向已软删除文件夹的项目 `folderId` 与子文件夹 `parentId` 归一为根（`''`），避免导出悬空引用；恢复后归属为根。
2. **清单归属、排序与版本规则**（`task_repository_project_commands.dart`）：
   - `_implCreateProject` 与 `_implUpdateProject` 的 outbox payload 都增加 `folderId`（空为 `null`）与 `sort`（当前 `sortOrder`）。本批不新增本地拖动排序入口：`sort` 只随创建/更新携带并在远端 metadata 读取时应用。
   - `_implUpdateProject` 的 name/color/archived 变化沿用现行逻辑（version+1、写 outbox）；payload 一并带上当前 `folderId`/`sort`（即使归属未变）。
   - `_implUpdateProject` 的 **仅 folderId 变化**：只写 `folder_id`、`folder_dirty=1`、`updated_at`；**不递增项目 version、不立即新增 outbox、也不改写任何已有 pending/in-flight `project_outbox` 的 payload**。这样旧服务端下版本保持与服务端一致，也避免同步在途时被改写 payload 导致响应快照覆盖新归属；服务端支持后由下一轮 `prepareFolderSync`（或无剩余 pending 后）携带归属。
   - `_implCreateProject` 保持 version=1；`folderId` 非空时 `folder_dirty=1`。
3. **补传入口**（`task_repository_sync_outbox.dart` 或新 `task_repository_folder_sync.dart`，由 `TaskRepository` 转发）：
   - `prepareFolderSync()`：仅当本次 metadata 声明 `project-folder-sync` 能力时，在应用 metadata（合并远端 folders/projects）之后、任务/组织器拉取与推送之前调用：
     - 文件夹：对 `project_folders` 中 `dirty=1` 且无 pending/conflict `organizer_outbox(kind='projectFolder')` 的行补 outbox。`base_version`：若该文档此前有任何 `organizer_outbox` 记录（done/conflict）则用当前本地 `version`，否则用 `0`（与写入助手一致；有 pending/conflict 的行跳过）。
     - 项目：只对 `projects` 中 `folder_dirty=1` 且无 pending/conflict `project_outbox`、且无该项目 `sync_conflicts(entity_type='project')` 的行补一条 `operation='update'`（`mutation_id=uuid`、`base_version=当前本地 version`、payload 为当前完整项目字段含 `folderId/sort`）。**不再使用 `folder_id != ''` 作为补传条件**（已同步且 `folder_dirty=0` 的项目不会重复入队）。补传不递增本地 version。**若目标 `folder_id` 非空且该文件夹已软删除、或存在 pending/conflict 的 `organizer_outbox(kind='projectFolder')`，则本轮跳过该项目**（等文件夹成功/冲突解决后的下一轮再补传，避免冲突期间每轮产生无意义项目 update）；目标为根（`folder_id=''`）不受此限制。
   - **备份恢复**：`backup_service.dart` 当前导出的 `projectFolders` 只有 `id/name/sort/parentId/icon/collapsed`，无 `version/updatedAt/dirty`；项目也只导出 `folderId`。保持备份格式不变，按现有 `ON CONFLICT(id) DO NOTHING` / 仅插入成功语义处理：**只对新插入的**文件夹置 `dirty=1`（version=1）、只对新插入且 `folderId` 非空的项目置 `folder_dirty=1` 并由 `_implEnqueueImportedProject` 在 create payload 携带 `folderId/sort`；已存在的本地同 ID 文件夹/项目保持现状、不覆盖、不重置 dirty。首次同步由上面的补传与推送流程上传；服务端同 ID 版本更高时进入 409 冲突。
4. **推送后清理**：
   - `QinghuiSyncClient.createProject/updateProject` 解析响应中的 `project` 快照并返回；控制器记录本次实际发送的 `sentPayload`（是否带 folder 字段、`folderId/sort` 值、mutationId）。成功标记该 mutation done 后，**仅当该项目已无 pending/conflict `project_outbox`** 才对快照做对齐：
     - `name/color/icon/updated_at` 与 `version`：仅当本地当前 name/color/archived 与快照一致（说明没有被后续编辑覆盖）时才写入并对齐 `version`/`updated_at`、清 `dirty=0`；若本地又产生新的 pending outbox，等最后一条成功后再处理。
     - `folderId/sort`：仅当本次 `folderSynced=true`（实际发送了 folder 字段）且本地当前 `folder_id/sort` 仍等于发送值（同步在途期间未被改走）时，才采用快照的 `folderId/sort` 并把 `folder_dirty=0`。旧服务端快照（无字段/`folderSynced=false`）、目标文件夹未确认而发送 `folderId:null`、或发送后本地改了归属（本地值与发送值不同）时，**一律保留本地 `folder_id/sort` 与 `folder_dirty=1`**；若 name/color/archived 与快照一致，仍对齐 `version/updated_at`，使下一轮补传基于正确的 baseVersion。
   - 由此解决旧服务端 no-op 不递增版本的问题：无 capability 时不发送 folder-only 变更、也不递增本地 version；服务端升级后补传以正确 baseVersion 成功。

### 5.3 同步客户端与控制器

1. `lib/data/sync/qinghui_sync_client.dart`
   - 抽出统一请求头构造器，让 `_get/_post/_put` **以及 `_sendJson`（PATCH 项目等）** 都带 `'X-Qinghui-Capabilities': 'project-folder-sync'`（对旧服务端无害）。
   - `SyncMetadataSnapshot` 增加 `capabilities`（从响应 `capabilities` 字符串列表解析）。
   - `createProject`/`updateProject` 返回服务端 `project` 快照（当前实现丢弃，仅合成 `SyncPushResult`），供控制器对齐本地版本与清 dirty。
2. `lib/application/sync_controller.dart`
   - 每轮 `_syncNow` 开始与会话/账号/服务器切换时把 `_folderSyncSupported` 重置为 `false`；`_pullMetadata` 只有在成功拿到 `/v1/metadata` 且解析到 `capabilities` 时才置 `true`，404/405 保持 `false`（不沿用上一会话状态）。
   - `_pullMetadata` 拆分/调整顺序：取回 snapshot → 计算 `_folderSyncSupported` → `_repository.applyRemoteMetadata(snapshot.raw, folderSyncEnabled: _folderSyncSupported)`（先应用 folders/filters/categories，再应用 projects；`_applyRemoteFolder` 跳过 dirty/pending；`_applyRemoteProjectMetadata` 按 5.4.2 的能力分支/版本优先规则合并）→ 能力具备时调用 `_repository.prepareFolderSync()` → 后续任务/组织器拉取。后续 `applyRemotePage`/`applyRemoteOrganizerEntity` 与冲突解决同样传入该能力布尔（默认 false，仓库不自行猜服务端能力）。这样 folder-only 本地修改先合到服务端最新项目版本，再以该版本作为补传 `baseVersion`，不会因本地 `updated_at` 较新早退后发送过期版本。
   - 推送顺序调整为：先推 `organizer_outbox(kind='projectFolder')` → 再推项目与任务 → 再推其他组织器/元数据。`_pushProjectFolders()` 是独立循环，只处理 `kind='projectFolder'` 的 pending 行；**`_pushOrganizer` 与 `pendingOrganizerMutations()` 必须排除 `kind='projectFolder'`**（只取 tag/dayPlan/listTemplate/boardColumns）。任何 projectFolder 行只走 `_pushProjectFolders` 的 attempt / 单事务成功 / 400 collapse 状态机，不能在 5xx 或前序失败后由 `_pushOrganizer` 再次取出重复发送而绕过它。
   - **单条错误隔离与在途安全（P1-8 / R7）**：
     - `_pushProjectFolders()`：按同一文件夹 `created_at ASC, rowid ASC` 顺序推送 pending 行（先重试已尝试的旧行，再推未发送的新行）。**HTTP 前**调用 `_repository.markOrganizerMutationAttempted(mutationId)` 把 `attempt_count++` 持久化，再 await 请求。**成功** → 在**单个 SQLite 事务**内调用 `_repository.applyOrganizerPushSuccess(mutationId, result.entity)`：该行置 done；**若同文档还有 pending 行，按服务端返回的 `entity.version` 重排它们（首条 base=`entity.version`，其后依次 +1；覆盖服务端 no-op `entity.version == base_version` 或回执重放返回旧版本的情况）**；`entity.deleted=true` 时在同一事务内执行 `applyFolderDeletionAccepted(id)`；仅在该文档无剩余 pending/conflict 时清 `dirty=0`、应用服务端实体；有更新 pending 时只置 done、不应用旧 entity（保留本地新编辑），下一行用重排后的 base 推送。**控制器外层不得再单独调用 markOrganizerMutationsDone/applyRemoteOrganizerEntity/applyFolderDeletionAccepted**（避免重复与崩溃窗口）。
     - 409 → `markOrganizerConflict`（同文档所有 pending/conflict 行一起进入冲突）+ 跳过该文件夹剩余行，继续下一文件夹；400/422 校验类 → `collapseOrganizerValidationFailure(documentId, mutationId)`：保留该失败行为唯一 pending（`attempt_count=0`）、其 payload 更新为当前最新本地文档、删除同文档其余未发送 pending 行（服务端 4xx 未写回执，复用该 `mutationId` 安全；base_version 保持原值）；记录错误并跳过同文件夹剩余行，继续下一文件夹；**网络/超时/5xx（`statusCode == null || >= 500`）→ 立即停止本轮文件夹推送并保留全部 pending（`attempt_count>0` 以待重试同 `mutationId` 幂等回放）、只记一次错误**，但仍继续执行后续任务与其他元数据同步。
     - `_pushPending` 的项目循环：**`SyncConflictException` 标记项目冲突、记录并继续下一项目（不 `rethrow`）**；400/422 等其他 4xx `SyncApiException` 按项目捕获——保持 pending、记录错误、继续下一项目（不阻断后续项目/任务）。若错误为文件夹引用类 400（payload 含文件夹字段）则去掉 `folderId/sort` 再试一次并把 `folder_dirty` 保留为 1；网络/超时/5xx 直接结束当前项目推送循环并保留 pending，避免逐项超时。
     - 任务批次推送与其他组织器/元数据推送、外部日历同步照常执行；冲突与错误汇总到同步页提示（本轮有成功项时保持同步可完成，仅提示冲突数），不作为整轮 `state.error` 阻断；仅网络/5xx 等致命错误按既有人工提示结束本轮。
   - **构建项目 mutation 时的文件夹处理**：
     - 能力缺失：复制 payload 并删除 `folderId`/`sort`，`folderSynced=false`，不改变 `folder_dirty`（原为 1 则继续保留 1）。
     - 能力具备：目标为根（`folder_id=''`）直接发送 `folderId: null` + `sort`，视为已确认（`folderSynced=true`）；目标为非空文件夹时，只有该文件夹已确认在服务端存在（本轮 metadata 列表、拉取或文件夹推送确认，或本地 `dirty=0` 且非 deleted）才带 `folderId/sort`（`folderSynced=true`）；否则发送 `folderId: null`（不发送未确认 ID）且 `folderSynced=false`、保留 `folder_dirty=1`。
   - 能力不具备（旧服务端）：
     - 跳过 `projectFolder` 的推送但保留 `organizer_outbox` pending 行；
     - 同步完成消息/同步页显示提示：`服务器版本不支持文件夹同步，文件夹仅保存在本机`（不写入 `state.error` 阻断同步）；
     - 任务、其他元数据、外部日历同步照常完成。
   - 推送结果应用：文件夹成功响应（`result.entity`）经 `applyRemoteOrganizerEntity` 写入本机（清 dirty）；项目成功响应后按 5.2 第 4 条与 `folderSynced` 对齐项目版本、清 `folder_dirty`。
   - **冲突解决前的能力确认**：冲突解决（`resolveConflictWithServer/KeepingLocal`）执行前，若本会话尚未成功读取过 `/v1/metadata` 能力（例如刚恢复会话、尚未首次同步），先请求一次 `GET /v1/metadata` 并解析 `capabilities`；网络失败则提示稍后重试，不得用初始 `false` 把新服务端当旧服务端处理。项目归属冲突使用服务端后，可再触发一次 metadata 刷新。

### 5.4 远端应用、冲突与合并

1. `task_repository_organizer_documents.dart` / `sync_outbox.dart`
   - `organizerSyncKinds` 增加 `'projectFolder'`（仅用于 outbox 推送/冲突归类；`organizer_documents` 表不存文件夹）。
   - `_applyRemoteOrganizerEntity(entity)` 在 `kind == 'projectFolder'` 时走独立 `_applyRemoteProjectFolder(entity)`，不写 `organizer_documents`：
     - 若存在未完成 `organizer_outbox(kind='projectFolder', document_id=id)`（pending/conflict），直接跳过（本地优先，等推送产生冲突）。
     - 读取 `data`：`name/icon/parentId/sort/collapsed/deleted`、`version`、`modifiedAt`；对 `deleted=true`：本机有该行时按实体软删除对齐版本/`dirty=0`，然后调用 `applyFolderDeletionAccepted(id)` 完成本地子文件夹/清单解绑，并**只改写 `attempt_count=0` 的未发送子文件夹 organizer payload**（不改 `project_outbox`/已尝试行；helper 不改 `updated_at`/version/dirty、不新增 outbox；服务端已在删除事务级联并下发子文件夹 `projectFolder` 变更与项目 `version+1`，本地随后按版本优先合并）。**即使本机没有该文件夹行（id 不存在），也调用 `applyFolderDeletionAccepted(id)` 按 `projects.folder_id=id` / `project_folders.parent_id=id` 解绑本地引用并只改写 attempt0 子文件夹行，不能因缺行跳过。** 对 `deleted=false` 做 upsert；仅当 `parentId` 指向本机已软删除的文件夹时按根级 `''` 落库（防止复活）；若只是本机暂时没有该文件夹（可能稍后拉取到），保留 `parentId`，不提前改写。
     - 应用远端更新时清除本机 dirty；不覆写本地同 ID 的未完成修改。
   - `_applyRemoteOrganizerPage` 已逐条调用 `_applyRemoteOrganizerEntity`，无需额外改动。
2. `task_repository_remote_metadata.dart`
   - `_implApplyRemoteMetadata` 的列表顺序改为**先应用 `folders`（以及 filters/categories），再应用 `projects`**，并接收控制器传入的 `folderSyncEnabled`（默认 false）。
   - Flutter 当前不从 `organizer/changes` 应用 `kind='project'` 实体（`organizerSyncKinds` 不含 project）；项目版本/归属对齐以 `/v1/metadata` 的版本优先合并为准（服务端级联同时写 project SyncChange 供旧客户端/CLI，Flutter 从 metadata 取同一版本与 `folderId:null`）。
   - `_applyRemoteFolder` 仅用于 `/v1/metadata` 的活跃文件夹列表合并：不把“列表中缺失”当作删除；当本地该文件夹 `dirty=1` 或存在 pending/conflict `organizer_outbox(kind='projectFolder')` 时必须跳过；对干净行改为**版本优先**：`remote.version >= local.version` 直接应用（等版本也应用，因为每次内容变更必递增版本；`/v1/metadata` 的文件夹项本来没有 `modifiedAt`，不依赖时间）；远端版本更低则保持本地。这样删除/墓碑确认后的解绑（不改 `updated_at`/version）能合并服务端级联的 `version+1`，失败 409 选择服务端后也能从 metadata 恢复父级关系。
   - `_applyRemoteProjectMetadata` / `_applyRemoteProject` 的合并规则（两条路径一致，均接收 `folderSyncEnabled`）：
     - 本地存在 pending/conflict `project_outbox`：沿用现有逻辑不覆盖（本地内容待推送/冲突解决）。
     - `folderSyncEnabled == false`（旧服务端，无 `project-folder-sync` 能力）：**旧 `main` 的 `/v1/metadata` 也带 `folderId`/`sort` 字段（通常为 null），必须忽略其文件夹语义**；只按版本优先合并 `name/color/icon/archived/version/updated_at`（`remote.version >= local.version` 直接采用，版本相等内容一致可幂等应用；不等版本按大小），**始终保留本地 `folder_id/sort` 与 `folder_dirty` 原值（不置 0、不创建归属冲突、不把 null 当移回根）**。服务端升级后由 `prepareFolderSync` 补传。
     - `folderSyncEnabled == true` 且本地 `folder_dirty=0`、无 pending outbox：版本优先合并内容；`folderId` 快照语义：非空字符串原样保存（本机暂未查到该文件夹也不清零、UI 暂按根展示）；`null` 时置本地 `folder_id=''`（正常回根）；缺 `folderId` 字段时保持本地；`folder_dirty` 保持 0。
     - `folderSyncEnabled == true` 且本地 `folder_dirty=1`、无 pending project_outbox：不能因 `localUpdatedAt > remoteModifiedAt` 早退；仅当远端 `version > local.version` 时处理（否则保持本地）：
       - 快照缺少 `folderId` 字段：采取远端 `name/color/icon/archived/version/updated_at`、`dirty=0`，保留本地 `folder_id/sort` 与 `folder_dirty=1`（不创建归属冲突）；随后 `prepareFolderSync` 以新版本为 `baseVersion` 补传，不 409。
       - 快照带 `folderId`（`null` 视为根 `''`）：若与本地 `folder_id` 一致，采取远端内容/版本、`dirty=0`、清 `folder_dirty=0`，并删除本项目由归属冲突产生的 sentinel 行（`sync_conflicts` 中 `entity_type='project' AND entity_id=? AND mutation_id=''`）；若不一致，**不覆盖本地整行（内容/版本/folder 均先不动）**，保留已有真实项目冲突（`mutation_id` 非空）不动；否则先删除旧 sentinel 再写入 `sync_conflicts(entity_type='project', entity_id=id, mutation_id='', server_json=远端快照)`；`prepareFolderSync` 跳过存在 `sync_conflicts` 的清单，交用户选择。
     - `folder_dirty=0` 的 `folderId` 语义同 `folderSyncEnabled == true` 的内容合并：版本优先（`remote.version >= local.version` 应用），`folderId` 非空保留、`null` 清回根、缺字段保持本地；文件夹删除/墓碑的解绑按 5.4.1 处理并保持 `folder_dirty=0`。
3. `task_repository_sync_conflicts.dart`
   - **项目冲突（含文件夹归属冲突，统一双向选择）**：冲突解决接口接收 `folderSyncEnabled`（控制器传入）：
     - `resolveConflictUsingServer` 的 `'project'` 分支：标记该项目所有 pending/conflict `project_outbox` done，删除该项目所有 `sync_conflicts`；按快照应用 `name/color/icon/archived/version/updated_at` 并 `dirty=0`。仅当 `folderSyncEnabled=true` 且快照包含 `folderId` 字段时才应用 `folderId/sort` 并置 `folder_dirty=0`；`folderSyncEnabled=false`（旧服务端）或快照缺 `folderId` 时保留本地 `folder_id/sort` 与 `folder_dirty` 原值（不得把原有 `folder_dirty=1` 清 0）。解决后可触发一次 metadata 刷新对齐其他字段。
     - `resolveConflictKeepingLocal` 的 `'project'` 分支对**所有项目冲突**允许：解析服务端快照 `serverVersion`；把该项目所有 pending/conflict `project_outbox` 置 done、删除所有 `sync_conflicts`；读取本地当前项目行（保留本地 `name/color/icon/archived/folderId/sort` 与 `folder_dirty`）；置本地 `version = serverVersion + 1`、`updated_at=now`、`dirty=1`，插入新的 `project_outbox(operation='update', base_version=serverVersion, mutation_id=uuid, payload=当前完整项目字段含 folderId/sort)`。这样同步/文件夹级联产生的 409 不会强迫丢弃本地内容或归属；若能力缺失，推送时仍按 5.3 去掉 folder 字段并保留 `folder_dirty`。
   - `resolveConflictUsingServer` 与 `resolveConflictKeepingLocal` 的组织器分支需识别 `projectFolder`：
     - 使用服务端：把该 id 所有 pending/conflict `organizer_outbox` 置 done、删除 `sync_conflicts` 行、用 `_applyRemoteProjectFolder` 应用服务端实体，`dirty=0`。本地删除只软删 F、未动子文件夹/项目/pending payload，所以服务端实体 `deleted=false` 恢复 F 后，本地归属自动恢复；若服务端实体 `deleted=true` 则 `_applyRemoteProjectFolder` 调 `applyFolderDeletionAccepted` 完成解绑。可再触发一次 metadata 刷新加速对齐。
     - 保留本地：把该 id 所有旧 `organizer_outbox` 置 done、删除冲突、从 `project_folders`（`includeDeleted:true`，墓碑仍保留 name/icon/sort）读取当前本地行；`ProjectFolder` 模型没有 `deleted` 字段，payload 的 `deleted` 必须由数据库 `deleted_at != null` 推导（或加读取辅助）；**即使本地 `deleted=true` 也不要在这里调用 `applyFolderDeletionAccepted`**（见 5.2.1 延迟解绑；UI 已按虚拟根展示）。仅以 `version = serverVersion + 1`、`updated_at=now`、`dirty=1` 插入新的 `organizer_outbox(kind='projectFolder', base_version=serverVersion, payload=本地文档)`；待该墓碑推送成功时由 `applyOrganizerPushSuccess` 在同一事务内调用 helper。若再次 409 并改选使用服务端，本地子项/项目/pending 从未改动，F 恢复即恢复全部归属。
   - 不能落到现有 `organizer_documents` 分支（文件夹不在该表）。
4. `task_repository_sync_outbox.dart`
   - `_implMarkOrganizerMutationsDone` / `_implMarkOrganizerConflict` 已按 `kind` 通用处理；对 `kind='projectFolder'`：完成且该文档无剩余 pending/conflict 时清 `project_folders.dirty=0`（新增分支，当前只更新 `organizer_documents`）；冲突时插入 `sync_conflicts(entity_type='projectFolder', entity_id=document_id, server_json=服务端实体)`。
   - 新增原子方法：`applyOrganizerPushSuccess(mutationId, entity)`（单事务：标记 done；同文档有剩余 pending 时按 `entity.version` 重排其 `base_version` 链；`entity.deleted=true` 时调 `applyFolderDeletionAccepted`；无剩余 pending/conflict 时才清 dirty 并应用实体，否则只标 done 不应用旧实体）、`markOrganizerMutationAttempted(mutationId)`（`attempt_count++`，HTTP 前持久化）、`collapseOrganizerValidationFailure(documentId, mutationId)`（400/422 后保留该行为唯一 pending、`attempt_count=0`、payload 取最新本地文档、删除同文档其余未发送 pending）。`_pushProjectFolders`/`_pushOrganizer` 成功路径统一调用 `applyOrganizerPushSuccess`，控制器外层不得再分开调用 mark/apply/helper；`pendingOrganizerMutations()` 只返回非 `projectFolder` 行。
   - 同步结果计数沿用 `_pushOrganizer` 返回数量，不改变现有同步摘要格式（可把文件夹计入组织器推送数）。
5. `lib/features/settings/sync_page.dart`
   - `organizerLabel` switch 增加 `'projectFolder' => '文件夹'`；
   - 冲突卡片说明复用组织器文案（“本地/服务端：文件夹”）；不新增页面。
   - 所有项目冲突对话框统一提供“使用服务端 / 保留本地（基于服务端版本重新上传）”两项；文案说明保留本地会以服务端最新版本为基准重传本地内容与文件夹归属，不再只允许采用服务端。

### 5.5 行为细节与边界

- **push 顺序与失败隔离**：文件夹必须在引用它的项目之前被服务端确认；`_pushProjectFolders` 先于 `_pushPending`。未能确认的文件夹对应的项目以 `folderId:null` 发送或暂缓，保留 `folder_dirty=1`，不丢归属；单条文件夹 400/409 或项目 400 不中止整轮同步，任务、其他组织器与外部日历照常推送。
- **根文件夹**：`folderId` 为空表示根，视为已确认状态（`folderSynced=true`）：发送 `folderId:null` 成功且快照确认后清 `folder_dirty=0`；移入根与远端墓碑回根之后不再重复入队。
- **旧服务端与未确认文件夹**：`/v1/metadata` 无 `capabilities` → 不发 `folderId/sort`、不推 `projectFolder`、也不因 folder-only 变更递增项目 version（保持与服务端一致）；**旧 `main` metadata 仍返回 `folderId`/`sort`（通常 null），能力缺失时必须忽略其文件夹语义，保留本地 `folder_id/sort` 与 `folder_dirty`，不生成归属冲突、不把 null 当移回根**；本地文件夹仍可创建/编辑/删除。能力开关每轮重置并在 metadata 404/405 或会话切换后保持 false。服务端升级后首次同步自动补传并成功，不出现永久 409。**响应快照未发送 folder 字段或 `folderSynced=false` 时绝不覆盖本地 `folder_id/sort`**；`folder_dirty` 只在快照确认且发送值未被在途修改时清 0。
- **旧客户端**：不发送能力头 → 看不到 `projectFolder` 增量；但其读取的 `projects` 响应与 `organizer/changes` 项目行会新增 `folderId/sort`，旧端均已确认忽略未知字段（Android `org.json.JSONObject`、Harmony 类型化 `JSON.parse`、iOS 开放模型），仍以旧客户端回归测试确认现有字段行为不变。旧端现有清单/任务/筛选器请求体不包含 `folderId`，不会触发新字段校验。
- **级联与 pending 改写**：文件夹删除由服务端在保存墓碑的同一事务内级联（子文件夹回根、项目清空 `folder_id`、逐项 `version+1` 并生成 `SyncChange`）。**本地删除只软删该文件夹并入队/合并墓碑，不改子文件夹/项目/pending payload**；UI 读取时把指向已软删除文件夹的子项/清单按根级虚拟展示（不改存储）。只有在服务端接受删除（墓碑推送成功）或收到远端墓碑时，才调用 `applyFolderDeletionAccepted(folderId)` 做本地解绑（不改 `updated_at`/version/dirty、不新增 outbox），并**只改写 `attempt_count=0` 的未发送子文件夹 organizer payload**（不改 `project_outbox`/已尝试/冲突行）；**冲突“保留本地删除”不提前调用 helper**，只重排新墓碑，待其成功时由 `applyOrganizerPushSuccess` 在同事务调用。若删除 409（包括保留本地后二次 409）改选“使用服务端”，本地子项/项目及 pending payload 从未被改动，恢复 F 即恢复全部归属。
- **文件夹 outbox 在途/合并/base_version**：同一文件夹最多一条已尝试/在途行（`attempt_count>0`）+ 一条未发送 pending（`attempt_count=0`）。未发送 pending 可原地更新 payload（base/mutationId 不变）；已尝试行绝不改 payload/mutationId，再编辑另插 pending（新 mutationId，暂定 base=对方 base+1）；冲突状态只写本地 dirty 不入队。无 pending/conflict 时 `base_version = 该文档有过任何 outbox 历史 ? 本地写入前 version : 0`。HTTP 前 `markOrganizerMutationAttempted`，成功后原子 `applyOrganizerPushSuccess`（标记 done、按 `entity.version` 重排剩余 pending 的 base、必要时同事务 helper、无剩余 pending 才应用实体/清 dirty；服务端 no-op 时 `entity.version` 可能等于 base，不能假设 +1）；超时/5xx 保留 attempt_count>0 与同 mutationId 原 payload 幂等重放；400/422 调 `collapseOrganizerValidationFailure` 合并为唯一 pending 待重试并跳过同文件夹剩余行。
- **虚拟根校验与备份**：删除待确认期间，保持原文件夹引用的项目/子文件夹编辑按虚拟根放行；显式改选已软删除文件夹、或用其创建新项时拒绝；备份导出把指向已软删除文件夹的项目 `folderId`/子文件夹 `parentId` 归一为根（`''`），恢复后不产生悬空引用。
- **本地验证与重复保存**：本地名称 1–80 字且拒绝控制字符（服务端 120 字更宽松，保留本地 80 字限制）；图标默认 `📂`、≤16 字符且拒绝控制字符；父级存在/不成环/排序非负双向校验；与当前文档完全相同的保存（含折叠值不变）不递增 version、不改 updated_at、不入队。
- **备份**：`backup_service.dart` 当前导出不含文件夹 `version/updatedAt/dirty` 与 `folder_dirty`；保持备份格式不变。按现有 `ON CONFLICT(id) DO NOTHING`/仅插入语义：只对新插入的文件夹置 `dirty=1`、`version=1`，只对新插入且带 `folderId` 的项目置 `folder_dirty=1` 并让 create payload 带 `folderId/sort`；已存在的本地同 ID 文件夹/项目保持现状不覆盖。首次同步先推文件夹再建项目；服务端同 ID 版本更高时进入 409 冲突，不静默覆盖。
- **版本对齐与项目冲突**：只有该项目已无剩余 pending/conflict outbox 时才用服务端快照对齐：name/color/archived 与快照一致才对 `version/updated_at` 与 `dirty`；`folderId/sort` 仅在 `folderSynced=true` 且本地值与发送值一致时采用并清 `folder_dirty`。同步在途期间用户改归属时保留新归属，等下一轮以正确 baseVersion 补传；旧服务端/未确认文件夹的快照不会清掉本地归属。**所有项目冲突（含级联引发的 409）均可选“使用服务端 / 保留本地”，保留本地以服务端版本为 base 重传，不强迫丢弃离线编辑；项目 409 只记录冲突并继续其余推送；项目快照与文件夹回执/helper 都在单事务内应用（`applyOrganizerPushSuccess`、`_applyRemoteProjectFolder`），失败整笔回滚保留 pending。**
- **metadata 先合并再补传 / 归属冲突**：`_pullMetadata` 先应用 metadata（folders 先于 projects，全部 clean 合并按版本优先：`remote.version >= local.version` 即应用，不依赖 `/v1/metadata` 文件夹项缺失的 `modifiedAt`）。能力缺失时旧服务端 metadata 的 `folderId/sort` 不参与文件夹语义，不产生冲突；能力具备时本地只有 `folder_dirty=1` 的归属变更、无 pending 内容编辑时，即使本地 `updated_at` 较新也不早退：远端 `version > local.version` 且快照带 `folderId` 时——与本地归属相同则合并远端内容/版本、清 `folder_dirty=0` 并清理归属 conflict sentinel（`mutation_id=''`）；不同则生成项目文件夹归属冲突（不覆盖本地、不自动推送，用户选择使用服务端或保留本地归属后按服务端版本重传）；快照缺 `folderId` 则合并远端内容/版本、保留本地归属与 `folder_dirty=1`，下一轮补传不 409。远端墓碑即使本机没有该文件夹行，也按 `projects.folder_id`/`project_folders.parent_id` 解绑本地引用并只改写 attempt0 子文件夹 organizer payload（不改 `project_outbox`/已尝试行）。冲突解决前若本会话能力未知，先请求 `/v1/metadata` 确认，不以初始 false 决策。

### 5.6 Flutter 测试清单

1. `test/sync_client_test.dart`：`_get/_post/_put/_sendJson`（含 PATCH 项目）都发送 `X-Qinghui-Capabilities: project-folder-sync`；`/v1/metadata` `capabilities` 解析；缺失时 `capabilities` 为空；`createProject`/`updateProject` 返回服务端 `project` 快照。
2. `test/metadata_test.dart`：已有本地 `dirty=1` 文件夹与 `folder_dirty=1` 清单在 `prepareFolderSync` 后产生 outbox；已同步且 `folder_dirty=0` 的归属项目不会被每轮重复入队；`_applyRemoteFolder` 跳过本地 dirty/pending 文件夹，不因 metadata 缺失删除本机文件夹；同批 metadata 中 folders 先于 projects 应用；**干净行版本优先：远端 version 更高或相等（>=）都应用，即使本地 `updated_at` 更晚；不依赖 `modifiedAt`（metadata 文件夹项实际无该字段，测试用真实形状）**；快照 `folderId` 为 null（且 `folder_dirty=0`）时项目回根、缺字段保持、非空原样保留（本机暂缺文件夹也不清零）；**能力缺失（旧服务端）时即使 metadata 含 `folderId`/`sort`（null）也保留本地 folder 与 `folder_dirty`、不产生冲突**；能力具备且本地 `folder_dirty=1` + 远端更高版本（本地 updated_at 较新）时：远端归属相同 → 合并内容/版本并清 dirty、清理 sentinel 冲突；归属不同 → 生成项目冲突且不改本地；缺字段 → 合并内容/版本并保留本地归属与 dirty。
3. `test/sync_controller_test.dart`：
   - 能力具备时先推 `projectFolder` 再推 `project`（记录请求次序）；带 `folderId`/`sort` 的清单 payload 正确；
   - 能力缺失时：不推 `projectFolder`、项目 payload 去掉 `folderId`/`sort`、folder-only 变更不递增项目 version、**响应快照不会清空本地 folderId/folder_dirty**；任务同步照常完成并给出提示；随后模拟服务端升级，补传一次成功且不再 409；
   - 能力具备但目标文件夹尚未确认（文件夹推送失败）：项目以 `folderId:null` 发送后仍保留本地归属与 `folder_dirty=1`，下一轮文件夹成功后补传；
   - 本地 folder-only 修改且客户端时钟晚于远端 `modifiedAt`、远端项目版本已前进：能力具备时远端归属相同 → 合并版本并清 `folder_dirty`（清理 sentinel 冲突）；归属不同 → 生成项目文件夹归属冲突（不自动推送、不覆盖本地）；能力缺失（旧服务端元数据带 `folderId:null`）→ 忽略其文件夹语义、合并版本并保留本地归属与 `folder_dirty=1`，服务端升级后补传使用最新 `baseVersion` 一次成功；能力具备但快照缺字段（异常）→ 合并版本、保留本地归属与 dirty，无冲突；
   - 项目冲突（含文件夹归属与普通字段冲突）两种处理：使用服务端 → 采用其内容与 folderId（能力具备时）、清 `folder_dirty`；保留本地 → 以服务端版本为 `baseVersion` 重传本地完整内容与 folderId，不丢离线编辑；**项目 409 只记录冲突并继续推送后续项目/任务/其他组织器**；文件夹删除 409 选择使用服务端后只恢复 F（子项/项目/pending payload 未被本地删除改动，归属保持）；pending 项目改名/子文件夹更新遇到文件夹级联 409 时可选保留本地并成功重传，不丢编辑；
   - 项目存在归属冲突期间继续编辑项目（名称/归属）并再次同步：新编辑与本地归属都保留，最终“保留本地”基于最新服务端版本一次重传成功，不出现只能采用服务端的死路；
   - 移入根文件夹（`folderId` 清空）或远端墓碑回根：发送 `folderId:null` 成功后清 `folder_dirty=0`，下一轮不再重复入队；目标文件夹处于 pending/conflict 时 `prepareFolderSync` 不为项目重复入队；
   - 文件夹 409：生成“文件夹”冲突后继续推送任务与其他组织器/元数据；文件夹/项目 400：保留本地与 pending，任务同步仍完成，项目 400 有一次去文件夹字段重试且保留 `folder_dirty`；网络/5xx 只中止当前推送循环并保留全部 pending；
   - `_pushOrganizer`/`pendingOrganizerMutations` 排除 `kind='projectFolder'`：文件夹推送 5xx/400 后本轮 `_pushOrganizer` 不得再次发送任何 projectFolder 行；所有文件夹行只由 `_pushProjectFolders` 走 attempt/成功原子/400 collapse 状态机；
   - 推送成功后按服务端快照清 `dirty`/`folder_dirty`/对齐版本；**同步在途时用户把项目移到另一文件夹，旧响应快照不覆盖新归属且 `folder_dirty` 保留，下一轮补传新文件夹**；
   - 能力状态：会话切换、metadata 404/405 后 `_folderSyncSupported` 为 false，不残留上一会话的 true。
4. 新 `test/folder_sync_test.dart`（Repository 层）：
   - 创建/改名/换图标/改父级/折叠/删除均递增 version 并生成 `organizer_outbox`；内容相同的重复保存与重复折叠不递增 version、不重复入队；名称/图标/控制字符校验；
   - 文件夹 outbox 在途/合并：未发送 pending（`attempt_count=0`）连续编辑原地更新 payload；发送前 `attempt_count>0` 后再次编辑另插 pending（新 mutationId），旧行成功只标 done 不应用旧实体覆盖新编辑；**旧行被服务端视为同内容 no-op（`entity.version == base_version`）时，仍按 `entity.version` 重排新 pending 的 base，下一行不产生 409**；模拟“超时后服务端已提交”再编辑重试旧 mutationId 同 payload 幂等回放，不触发 `MUTATION_REUSED`；400/422 后 `collapseOrganizerValidationFailure` 合并为唯一 pending（最新本地 payload、attempt_count=0）且跳过同文件夹剩余行，后续编辑可继续合并重试；409 时同文件夹行全部进入同一冲突，不继续发送；
   - 存量 `dirty=1`/`version=1` 且无 outbox 的旧本地或备份文件夹（第一次写入/改名/删除）入队 `base_version=0`，服务端创建/墓碑成功，不出现 404/500/永久 pending；
   - 本地删除：只软删文件夹并入队/合并墓碑；**子文件夹、项目、pending payload 在删除被接受前完全不变**，UI 把指向已删文件夹的引用按根显示，且编辑项目名称/子文件夹（保持原引用）按虚拟根放行、显式改选/新建指向已删文件夹被拒、备份导出把此类引用归一为根（`''`）；`applyOrganizerPushSuccess` 成功时在同一事务调用 `applyFolderDeletionAccepted` 才清本地 `parent_id/folder_id` 并改写**仅 `attempt_count=0` 的 pending 子文件夹行** `parentId`（**绝不改任何 `project_outbox` payload 或 `attempt_count>0` 的已发送行**；项目 `folder_id` 已由 helper 清空，项目旧 payload 重试走 409 双向冲突/400 去字段重试）；不改 `updated_at`/version、不新增 outbox；异常注入时 outbox 仍 pending、引用未改写（事务回滚）；远端墓碑也走同一事务 helper；
   - 冲突两分支（使用服务端/保留本地）：文件夹 409 使用服务端只恢复 F、不调用解绑 helper，原有子项/项目/pending payload 保持 F；保留本地（`deleted=true`）**不立即解绑**，只清理旧 outbox/冲突并以 `serverVersion+1` 入队墓碑；若二次 409 改选使用服务端，子项/项目/pending 仍完整保留 F；服务端 `deleted=false` 恢复冲突后下一次本地编辑 `base_version` = 服务端确认版本，不再次 409；墓碑成功时 helper 与 done 同事务；
   - 远端 `projectFolder` 墓碑：创建/更新/删除/恢复；有 pending 本地修改时跳过；软删并调用 `applyFolderDeletionAccepted`，不新增 outbox/不改 version/updated_at/dirty；指向已删除父级的旧文档按根级落库；**本机没有该文件夹行时墓碑仍按 projects.folder_id / project_folders.parent_id 解绑本地引用并只改写 attempt_count=0 子文件夹 organizer payload（不改 project_outbox/已尝试行）**；
   - 项目冲突（含归属冲突）：sentinel `sync_conflicts(entity_type='project', mutation_id='')` 一条；远端归属恢复一致时下次 metadata 清除 sentinel 并清 `folder_dirty`；使用服务端采用其 folderId/内容并清 `folder_dirty`；保留本地以服务端版本为 base 重传本地完整字段（含本地 folderId）并保留 `folder_dirty`；`prepareFolderSync` 在项目存在冲突时不补传；**会话恢复后未首次同步就解决冲突时，先请求 metadata 获取能力，再决定使用服务端是否应用 folderId**；
   - 项目归属只改 `folderId` 时不递增 `projects.version`、不立即新增 outbox、也不改写已有 pending outbox 的 payload；等 pending 推送完成后下一轮再补传；
   - 首次 `applyRemoteMetadata` 同时包含 folder 与引用它的 project 时（folders 先应用）项目归属保留；项目先于文件夹到达/文件夹暂未到达时保留 folderId 不自作落根；父子文件夹乱序时未到达的 parentId 不提前改写，只有父级墓碑才清到根；
   - 旧服务端缺失 capabilities 时本地操作仍成功。
5. `test/sync_integrity_test.dart` / `test/backup_service_test.dart`：更新旧的 metadata 覆盖 dirty 文件夹断言；文件夹墓碑不被旧备份复活；备份恢复只对新插入的文件夹置 `dirty=1`、对新插入且带归清单置 `folder_dirty=1`，已有同 ID 文件夹/项目不被覆盖或重置；首次同步（先推文件夹再建/更新清单）能上传归属；服务端同 ID 高版本走冲突。
6. `tool/sync_smoke.dart`：扩展 `_sync`/项目推送 helper——按 `operation` 分派 `createProject`/`updateProject` 并应用返回快照；`_sync` 先取 metadata → `applyRemoteMetadata` → 能力具备时 `prepareFolderSync` → 拉取与推送；先推 `projectFolder` 再推项目。新增两设备真实服务端往返片段：设备 A 建文件夹→把已有清单移入→同步；设备 B 同步后看到文件夹与清单归属；B 改名/折叠→A 同步看到；B 删除→A 同步看到删除且清单回根。

## 6. 文档更新

合并仓库 PR 中同步更新：

- `README.md`（统一产品说明、模块表、构建/测试/部署入口、旧 Release 链接）。
- `AGENTS.md`（新增服务端/CLI/Web/部署分区与其门禁；把旧原生仓库描述改为归档分支）。
- `docs/ARCHITECTURE.md`（统一仓库与同步边界；文件夹同步协议引用）。
- `docs/MIGRATION_STATUS.md`（迁移实施时记录仓库切换与验证证据；本 PRD 阶段不写“已完成”）。
- `docs/REVIEW_FINDINGS.md` 的 R-P1-21（文件夹仅本地）在文件夹同步实现后更新状态与证据。
- `docs/API.md`、`docs/SYNC_INTEGRATION.md`、`docs/ADMIN_CONSOLE.md`、`docs/USER_SYSTEM.md`、`docs/AGENT_RELEASE_RUNBOOK.md`、`docs/RELEASING.md`：去掉已不存在的旧原生路径；补充 `projectFolder`/`folderId`/`sort`/能力头/`/v1/metadata` 能力声明；注明旧 `docs/reference/legacy/` 与归档分支关系。

## 7. 验证命令与门禁

在统一仓库（迁移后）执行：

```sh
# Flutter 客户端与 Agent Runtime
./scripts/check.sh

# 服务端
(cd server && go test -count=1 ./... && go vet ./...)

# 同步契约
(cd tools/sync-contract-runner && go test -count=1 ./... -report /tmp/qh-sync-contract.json)

# CLI 与对外 Skill 检查
(cd tools/qinghui-cli && go test -count=1 ./... && go vet ./...)

# 管理后台（Node 26 无 Corepack：用 npm 安装 pnpm@11.25.0 或 npx 固定版本）
(cd web/admin && npx --yes pnpm@11.25.0 install --frozen-lockfile \
  && npx --yes pnpm@11.25.0 typecheck \
  && npx --yes pnpm@11.25.0 test \
  && npx --yes pnpm@11.25.0 build:embed)

# 真实服务端 + Flutter 同步冒烟（临时 SQLite，使用独立端口/临时目录）
SMOKE_DIR="$(mktemp -d)"
(cd server && QINGHUI_DATABASE_URL="sqlite:///$SMOKE_DIR/qh-smoke.db" \
  QINGHUI_SECRET_KEY="local-smoke-secret" QINGHUI_ALLOW_REGISTRATION=true \
  QINGHUI_EXTERNAL_SYNC_ON_BOOT=false go run ./cmd/qinghui &)
dart run tool/sync_smoke.dart http://127.0.0.1:8080

# 容器（可选但建议在迁移验收时跑一次）
docker build -t qinghui-tasks:verify .
docker run --rm -p 18080:8080 qinghui-tasks:verify &
curl -fsS http://127.0.0.1:18080/health
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18080/admin/
```

注意：以 `go run` 启动的冒烟结束时要按进程组清理；不要提交临时数据库、构建产物或证据 JSON。`./scripts/check.sh` 会按 Flutter 规则校验生成物与隐私，服务端/CLI 迁移不得改变其门槛。

## 8. 实施顺序与提交拆分

1. **文档评审**（当前）：本文档与 PRD 先在 Flutter 仓库分支独立只读评审；主人确认后，先把文档合并到 Flutter `main`（或显式纳入 `flutter-main` 抓取），再做下一步。
2. **仓库统一 PR**（旧仓库 `main` ← `flutter-main` 不相关历史合并）：
   - 第 2 节归档命令；临时克隆合并；按第 3 节搬运与冲突解析；
   - 修改跨仓引用、.gitignore/CI/README/AGENTS/文档；
   - 跑第 7 节全套迁移验收（此时尚无文件夹同步，`sync_smoke` 不含文件夹段）；
   - 提交 `chore(repo): unify Flutter client with server, CLI and admin`；PR 必须使用 **Create a merge commit** 合并，并验证 `b8104e03` 与 `5fa87fe5` 都成为 `main` 祖先。
3. **服务端文件夹同步 PR**：按第 4 节实现并跑服务端/契约测试；含 v7 SQLite 升级测试与旧客户端兼容回归。
4. **Flutter 文件夹同步 PR**：按第 5 节实现并补测试；扩展 `tool/sync_smoke.dart` 文件夹段；跑 `./scripts/check.sh` 与真实服务端冒烟；更新状态/文档。
5. **发布入口核对**：CLI+Skill 打包演练、旧 Release 链接检查、docker 构建、CI 任务在统一仓库触发验证；不改旧 Release，不建新 tag（除非主人另行发版）。
6. **收尾**：在得到主人授权后清理旧 worktree 与旧分支；不删除归档 tag/分支与旧 Release。

每笔 PR 独立可回滚；文件夹同步依赖统一仓库里的 `server/` 与 Flutter 客户端，故在统一合并前不切换线上服务端，也不把两笔 PR 混成一次不可审查的大提交。

## 9. 评审重点与风险清单

1. **范围控制**：确认本次不整包迁入 `fix/import-export-recovery`；只移植文件夹同步切片；不要把 `task-note-65536`、导入导出实体、`descriptionFormat`、模板/日计划删除语义一并带入。
2. **网络协议兼容**：旧服务端（无 capability）不能被新 App 的 `folderId`/`sort` 卡住，且 folder-only 变更不递增项目版本；旧客户端（无 capability）收不到 `projectFolder`，但会收到项目新增的 `folderId/sort`（已确认旧端忽略未知字段，仍以旧端回归测试验证）；`/v1/metadata` 的 `capabilities` 必须与 `X-Qinghui-Capabilities` 的启用条件一致，并在每轮同步/会话切换时重置。
3. **推送顺序与重试**：文件夹必须在清单前确认；单条文件夹 400/409、项目 400 或项目 409 都不阻塞任务与其他元数据/外部日历（项目 409 只记录冲突并继续）；失败保留 pending；同 `mutationId` 重放幂等；所有项目冲突（含级联引发的 409）均提供“使用服务端 / 保留本地（以服务端版本为 base 重传）”两种选择，不强迫丢弃离线编辑；旧服务端能力缺失时保留本地 folder 与 `folder_dirty`。
4. **删除与墓碑**：删除不物理删、不复活；**服务端在墓碑事务内级联**（子文件夹回根、项目清空归属、逐项 version+1/SyncChange）；客户端删除只软删文件夹并按虚拟根展示（编辑校验/备份按虚拟根规则），不改子项/项目/pending payload；仅在服务端接受或远端墓碑时由同一事务的 `applyOrganizerPushSuccess`/`_applyRemoteProjectFolder` 调用 `applyFolderDeletionAccepted`（仅本地解绑 + 只改写 attempt_count=0 的未发送子文件夹 organizer payload；不改 `project_outbox`/已尝试/冲突行）；冲突“保留本地删除”不提前解绑（二次 409 改选使用服务端不丢归属）；`updated_at` 不改，metadata/文件夹合并按版本优先（`remote.version >= local.version`）。
5. **版本与 dirty**：文件夹写操作按“单文件夹最多一条已尝试/在途行 + 一条未发送 pending；未发送可原地合并 payload；已尝试行再编辑另插 pending 新 mutationId、base+1；无 pending/conflict 时 base = 有 outbox 历史 ? 写入前本地 version : 0”维护；先在 HTTP 前持久化 `attempt_count++`；成功、失败、超时按 `applyOrganizerPushSuccess`（单事务、若仍有更新 pending 只标 done）/保留 pending 幂等重放/400 422 `collapseOrganizerValidationFailure` 处理。项目只对真正发送到服务端的字段变更递增版本（folder-only 不改版本），服务端项目快照用于对齐版本；`folder_dirty` 只在带 `folderId/sort` 的推送成功后清除；能力缺失时忽略旧 metadata 的 `folderId/sort`、保留本地 folder/dirty、不产生冲突；`prepareFolderSync` 仅以 `folder_dirty=1` 且无项目冲突触发补传；备份恢复仅对新插入行置 dirty；`_applyRemoteFolder` 不覆盖本地 dirty/pending。
6. **数据迁移**：服务端仅新增可空/带默认值列，旧二进制可忽略；SQLite v7→升级测试必跑；Flutter schema v14 不加表/列，但要验证历史 `dirty=1` 数据补传。
7. **Git 与发布安全**：不 force push；旧 main 先快进推送并打归档 tag/分支；PR 只能 **Create a merge commit**，合并后验证双父与祖先；旧 6 个 Release 与 Issue #3 不变；未合入分支只归档。
8. **CI 与路径**：`tools/testdata/sync-contract/v1.json` 必须随迁；`sync-contract-runner` 默认报告改到 `build/sync-contract/`，不再写被跟踪的 `docs/android/evidence/...`；`web/admin` 在 Node 26 用 `npm install -g pnpm@11.25.0` / `npx pnpm@11.25.0`（无 Corepack）；旧 Android/Harmony CI 不迁入；`package-flutter.sh` 不再引用旧仓路径；合并前运行 `./scripts/check.sh` 与 `git diff --check`，文档不得含本机绝对路径。
9. **不在本批的后续**：导入导出/TickTick/CSV/完整备份恢复、长文本门禁、CLI 新元数据覆盖、S3、后台无头同步、真机/读屏验收；不要用本批 PR 顺手扩大范围。
