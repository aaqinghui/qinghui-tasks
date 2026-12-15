# 清辉清单发版规范

本文是 AI 和开发者准备正式发布时的唯一入口。它定义分支、版本、更新日志、测试和发布
顺序。更新日志格式见[模板](releases/TEMPLATE.md)；CLI/Skill 的独立发布细节见
[Agent 发布 Runbook](AGENT_RELEASE_RUNBOOK.md)。

## 0. 用户验收门禁

- “准备版本”“看发布流程”“打个候选包”只输出候选构建和发布方案，不等于发布。
- 没有用户当轮明确的“推送 / 打 tag / 发布 / 可以发”指令，不得 push、打 tag、创建 GitHub Release，也不得在 `docs/releases/<tag>.md` 写“发布日期”。
- 用户未完成验收时，release 记录状态写“候选/未发布”，`versionCode` 和更新日志可以准备，但不得对外分发。
- 发布前确认：用户验收结论、最终树门禁、版本码唯一、签名/哈希、更新日志模块齐全、CLI/Skill 是否需要先发。

## 1. 分支模型

`main` 仍然是唯一主干和集成来源。功能先合入 `main`，发版时再切一个短生命周期的
`release/x.y.z` 分支。

```text
main ──●──●──●──●──●──●──●
        \             /
         release/x.y.z
              │
              └── tag vX.Y.Z
```

规则：

1. 功能分支从最新 `main` 创建，完成后先合回 `main`。
2. 功能冻结后，从最新 `main` 创建 `release/x.y.z`。
3. release 分支只允许：
   - 版本号和版本码；
   - `docs/releases/<tag>.md` 更新日志；
   - `docs/DELIVERY.md` 交付记录；
   - 发版阻塞的修复。
4. release 分支不再合入新功能。需要新功能时，先合入 `main`，再决定是否进入下一版。
5. 在 release 分支完成测试和构建，并取得用户当轮明确的发布指令后打 `vX.Y.Z` tag，由 GitHub Actions 发布。
6. 发版完成后把 release 分支合回 `main`，再删除 release 分支。
7. 不需要冻结/集中验收时，可以直接在 `main` 上打 tag，但仍要先完成同样的测试、
   更新日志和用户验收门禁。

## 2. 版本规则

### Android 与 HarmonyOS

应用版本按兼容性递增，`versionCode` 每次对外发布至少加 1：

- 修订版本：文案、样式、非破坏性 bug 修复、局部交互优化，例如 `1.9.1 -> 1.9.2`。
- 次版本：新增用户可见功能、兼容字段、页面或设置项，例如 `1.9.2 -> 1.10.0`。
- 主版本：删除/重命名字段或页面、不可逆迁移、同步/API 不兼容。

修改位置：

- `app/build.gradle.kts` 的 `versionCode` 和 `versionName`
- `harmony/AppScope/app.json5` 的 `versionCode` 和 `versionName`

### CLI 与 Skill

CLI 和 Skill 使用独立版本，tag 为 `qinghui-cli-vX.Y.Z`，Skill 包名与同一版本一致：

`qinghui-tasks-skill-X.Y.Z.tar.gz`

应用 Release 会自动附带**最新的 CLI tag** 对应的 CLI/Skill。因此：

- CLI/Skill 有变化：先发布新的 `qinghui-cli-vX.Y.Z`，再发应用 tag。
- CLI/Skill 没有变化：应用 tag 直接附带现有 CLI/Skill 版本。
- CLI/Skill 有变化但没有新 tag：应用发布 workflow 会失败，避免把未发布内容标成旧版本。

## 3. 更新日志

每次发布必须在 release 分支提交：

```text
docs/releases/<git-tag>.md
```

例如：

- 应用：`docs/releases/v1.9.2.md`
- CLI：`docs/releases/qinghui-cli-v0.4.0.md`

GitHub Actions 会读取这个文件作为 Release 说明；文件缺失时发布直接失败。

### 分节顺序

按用户能感知的影响排序，空分节可以删除：

1. `## 新增`
2. `## 改进`
3. `## 修复`
4. `## 数据与升级`
5. `## 文档与构建`
6. `## 已知问题`
7. `## 安装`

### 条目格式

每条必须写成“类型（模块）：用户可感知的结果”：

```text
- 新增（日历视图）：支持调整月视图中显示字数。
- 修复（任务）：修复任务删除后，在已完成中无法删除。
```

不要只写 commit 原文，也不要写“优化代码”“更新若干内容”这类无法确认影响的话。

### 类型

- `新增`：新的用户能力、页面、设置项、命令或兼容能力。
- `改进`：体验、性能、布局、交互、默认值或兼容性提升，不是修 bug。
- `修复`：明确的错误、回归、数据问题或异常行为。
- `安全`：权限、数据保护、凭据或安全边界变化。
- `文档`：用户安装、使用、迁移或开发者文档变化。
- `构建`：发布、CI、签名、打包流程变化；不面向普通用户时可放最后一节。

### 模块

模块写用户能认出的对象或区域，例如：

`任务`、`清单与分类`、`日历视图`、`月视图`、`矩阵`、`搜索`、`最近删除`、
`已完成`、`设置`、`外观`、`同步`、`备份与恢复`、`外部日历`、`今日/周历小组件`、
`通知与提醒`、`Android`、`HarmonyOS`、`CLI`、`Skill`、`服务端`。

### 写作要求

- 写用户结果，不写实现细节；必须能回答“用户会看到什么变化”。
- 一条只描述一个变化；同一模块的多个变化可以合并成一条，但不能丢掉关键差异。
- 修复要写清“修复了什么”，不要只写“修复若干问题”。
- 数据迁移、最低版本、旧服务端兼容必须写进“数据与升级”。
- 未完成、未验证或需要用户手工处理的事项写进“已知问题”。
- 不写 token、密码、内部地址、设备 UDID、真实用户数据或未公开的部署信息。
- 不在公开更新日志里堆 commit hash；提交记录放在 `docs/DELIVERY.md`。

## 4. AI 发版步骤

以下步骤从仓库根目录执行。所有命令先确认没有用户未提交改动。

### 4.1 收集本批变化

```bash
git fetch origin main
git switch main
git pull --ff-only
PREV_TAG="$(git describe --tags --match 'v*' --abbrev=0)"
git log --oneline --no-merges "$PREV_TAG"..HEAD
git diff --stat "$PREV_TAG"..HEAD
```

根据提交、PR、`docs/DELIVERY.md` 和实际页面行为，按“新增/改进/修复/数据与升级/
文档与构建”归类。不要只按 commit 标题直接抄。

### 4.2 创建 release 分支

```bash
python3 tools/agent_worktree.py start "release/1.9.2"
# 进入脚本输出的 worktree 路径
python3 tools/agent_worktree.py check
```

分支名使用 `release/<versionName>`；worktree 路径按脚本输出为准。

### 4.3 写版本和更新日志

1. 修改 Android 和 HarmonyOS 的 `versionCode`/`versionName`。
2. 如 CLI/Skill 有变化，先按
   [Agent 发布 Runbook](AGENT_RELEASE_RUNBOOK.md#5-cli-与-skill-的-github-release)
   发布新的 CLI tag；否则应用发布使用现有 CLI tag。
3. 从[模板](releases/TEMPLATE.md)创建 `docs/releases/<tag>.md`。
4. 更新 `docs/DELIVERY.md`：版本、提交、安装包路径、SHA-256、测试结果和已知问题。

### 4.4 运行门禁

发布门禁必须在 tag 对应的构建输入上有结果。release 分支已对同一输入跑过时，打 tag 不要求本地重跑；
CI 仍从 tag 的干净输入重新构建 Android 正式包、运行对应测试并验签，两处结果是不同环境的证据，
不算重复。构建或版本脚本读取 tag 时，tag 元数据属于构建输入，不能沿用旧结果。

```bash
./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleRelease
(cd harmony && hvigorw test --mode module -p product=default -p module=entry@default --no-daemon)
(cd harmony && hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon)
(cd tools/qinghui-cli && go test ./... && go vet ./...)
```

涉及服务端时同时执行：

```bash
(cd server && go test ./... && go vet ./...)
```

设备验收只在需求方当轮明确要求时执行；未执行时在交付记录写明“未做设备验收”。

### 4.5 提交、推送 release 分支、打 tag

```bash
git add app/build.gradle.kts harmony/AppScope/app.json5 docs/releases docs/DELIVERY.md
git commit -m "发布：1.9.2"
git push origin release/1.9.2

git tag -a v1.9.2 -m "发布：清辉清单 1.9.2"
git push origin v1.9.2
```

release 分支的 push 只运行验证；tag 的 push 才构建并发布。GitHub Actions 会：

- 构建 Android 正式 APK；
- 打包最新 CLI tag 的 CLI/Skill；
- 读取 `docs/releases/v1.9.2.md` 作为 Release 说明；
- 在同一个 Release 中上传 APK、CLI、Skill 和校验文件。

### 4.6 发布后验证

```bash
gh release view v1.9.2
gh release download v1.9.2 --pattern 'qinghui-android-*.apk' --pattern '*.sha256'
gh release download v1.9.2 --pattern 'qinghui-tasks-skill-*.tar.gz'
```

至少核对：

- APK 包名、`versionCode`、`versionName`；
- 签名证书 SHA-256 与正式 keystore 一致；
- APK `.sha256` 校验通过；
- CLI tar 可解压、`qinghui version` 正确；
- Skill tar 包含 `SKILL.md`、`LICENSE`、`THIRD_PARTY_NOTICES.md`、`agents/openai.yaml`。

### 4.7 合回 main 并清理

```bash
git switch main
git pull --ff-only
git merge --no-ff release/1.9.2
git push origin main
git branch -d release/1.9.2
git push origin --delete release/1.9.2
```

如果 release 分支没有独立提交（只打了 tag），可以跳过合并；但不要把 release 分支
留成长期分支。

## 5. 发版检查清单

- [ ] 所有功能已合入 `main`，release 分支没有新功能。
- [ ] Android/HarmonyOS 版本码已递增，版本名与 tag 一致。
- [ ] `docs/releases/<tag>.md` 存在，新增/改进/修复都标明了模块。
- [ ] CLI/Skill 有变化时已先发布新的 `qinghui-cli-vX.Y.Z`。
- [ ] Android 单测、Lint、`assembleRelease` 通过。
- [ ] HarmonyOS Hypium 和 HAP 构建通过（未做设备验收时明确记录）。
- [ ] CLI `go test ./...`、`go vet ./...` 通过。
- [ ] release 分支已推送，tag 已推送，Actions 成功。
- [ ] Release 资产、包名、版本、签名和 SHA-256 已核对。
- [ ] release 分支已合回 `main` 并删除，`main` 已推送。
- [ ] `docs/DELIVERY.md` 已记录发布 URL、资产和未验证项。

## 6. 回滚与修复

- 发现发布错误时，优先在 `main` 修复，再用新的 patch 版本发布；不要替换已发布 tag 的资产。
- 已发布版本确实需要更正时，递增版本码并发布新 tag；只有刚发布且尚未分发、需求方明确
  同意时，才替换原资产。
- 数据迁移不可逆时，先在 release 分支验证全新安装和上一版本升级，再发布。

## GitHub Actions 与签名

自动构建覆盖服务端、同步契约、助手运行时、CLI、Skill 和 Android；HarmonyOS 需要装有 DevEco Studio
和 HarmonyOS SDK 的 self-hosted macOS runner，暂未接入。

### 触发方式

- Pull Request：运行服务端 Go 测试与 vet、同步契约、共享规则与 SQLite 回执检查、助手工具目录与双端内置产物比对、CLI 测试、Android 单测/Lint/Debug 构建，不产出发布包。
- push `main` / `release/**`：只运行同一组验证，不产出正式 APK 或 CLI/Skill 归档。
- tag `vX.Y.Z`：构建 Android 正式 APK，并把当前最新 `qinghui-cli-vX.Y.Z` 的 CLI/Skill
  一起放进同一个 GitHub Release。
- tag `qinghui-cli-vX.Y.Z`：通过服务端与助手检查后构建并发布 CLI 与 Skill。
- `workflow_dispatch`：手动触发验证；只有 tag 才产出发布包。

正式 Android 包使用 `com.qinghui.tasks`；`com.qinghui.tasks.trial` 只保留给本地调试，
不再作为自动构建产物。

应用 tag 发布前，CLI 和 Skill 必须与最新 `qinghui-cli-vX.Y.Z` 完全一致；如果
`tools/qinghui-cli/` 或 `.agents/skills/qinghui-tasks/` 有变化，先发布新的 CLI tag，
否则应用发布 workflow 会直接失败，避免把未发布内容标成旧 CLI 版本。

每个 tag 必须提交对应的更新日志文件：

- 应用：`docs/releases/vX.Y.Z.md`
- CLI：`docs/releases/qinghui-cli-vX.Y.Z.md`

文件缺失时 workflow 不会创建 Release。更新日志格式和 AI 发版步骤见
本文第 3、4 节。

### Android 签名 Secrets

在仓库 `Settings -> Secrets and variables -> Actions` 添加：

| Secret | 值 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | `qinghui-release.jks` 的 Base64 文本 |
| `ANDROID_KEYSTORE_PASSWORD` | keystore 密码 |
| `ANDROID_KEY_ALIAS` | `qinghui-release` |
| `ANDROID_KEY_PASSWORD` | key 密码（当前与 keystore 密码相同） |

本机正式签名材料默认放在：

```text
~/.qinghui-signing/android/release/
```

该目录包含 keystore、密码、Base64 文本和证书指纹。**不要提交到 Git，也不要通过聊天发送密码。**
至少备份到两个离线或加密的安全位置。

当前正式签名证书 SHA-256：
`75:C8:8E:83:18:DE:8E:84:1E:35:8C:8C:74:49:CA:D9:78:E9:F3:B7:DB:EE:29:2E:25:80:57:F9:67:ED:0E:46`

使用已登录的 `gh` 可以直接上传：

```bash
SIGN_DIR="$HOME/.qinghui-signing/android/release"
gh secret set ANDROID_KEYSTORE_BASE64 \
  --repo aaqinghui/qinghui-tasks < "$SIGN_DIR/qinghui-release.jks.b64"
gh secret set ANDROID_KEYSTORE_PASSWORD \
  --repo aaqinghui/qinghui-tasks < "$SIGN_DIR/password.txt"
gh secret set ANDROID_KEY_ALIAS \
  --repo aaqinghui/qinghui-tasks --body qinghui-release
gh secret set ANDROID_KEY_PASSWORD \
  --repo aaqinghui/qinghui-tasks < "$SIGN_DIR/password.txt"
```

未配置 `ANDROID_KEYSTORE_BASE64` 时，push `main` 只构建 Debug；发布 `vX.Y.Z` tag 会失败，
避免产出未签名的正式包。

### 本地构建

Gradle 默认从 `~/.qinghui-signing/android/release/qinghui-release.jks` 读取正式签名，
同目录没有 `password.txt` 时再读环境变量：

```bash
export QH_ANDROID_KEYSTORE_PATH=/path/to/qinghui-release.jks
export QH_ANDROID_KEYSTORE_PASSWORD='...'
export QH_ANDROID_KEY_ALIAS=qinghui-release
export QH_ANDROID_KEY_PASSWORD='...'

./gradlew :app:assembleRelease
```

正式 APK 输出为 `app/build/outputs/apk/release/app-release.apk`，包名 `com.qinghui.tasks`。
本地试用构建仍可使用 `:app:assembleTrial`，它使用 debug 签名，不能作为正式升级包。
