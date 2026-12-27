# qinghui CLI

供人和 Agent 使用的清辉清单命令行。CLI 使用 Go + Cobra，通过清辉服务器 HTTP API
读写任务，并读取已订阅的 ICS/WebCal/CalDAV 外部日程；不创建本地任务数据库，不依赖 Python。

维护、版本和 GitHub Release 流程见
[`docs/AGENT_RELEASE_RUNBOOK.md`](../../docs/AGENT_RELEASE_RUNBOOK.md)。

## 安装发布版

下面的 0.3.3 发布包支持任务管理。仓库源码还支持只读外部日历查询，0.3.3 发布包不含 `calendar events`。先用 `qinghui version` 核对安装版本，外部日历能力按下文的[命令检查](#只读外部日历)确认。

CLI 和 Codex Skill 是两个独立交付物。发布资产位于
[`qinghui-cli-v0.3.3`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.3)。

仓库公开后可直接下载。若 `gh` 尚未登录或遇到 GitHub API 限流，可先执行 `gh auth login`，
或设置具有公开仓库读取权限的 `GH_TOKEN`。下面的命令同时安装 CLI 和 Skill：

```bash
set -eu
TMP_DIR="$(mktemp -d)"
gh release download qinghui-cli-v0.3.3 \
  --repo aaqinghui/qinghui-tasks \
  --dir "$TMP_DIR" \
  --pattern 'qinghui-0.3.3-linux-amd64.tar.gz' \
  --pattern 'qinghui-tasks-skill-0.3.3.tar.gz' \
  --pattern 'qinghui-0.3.3-SHA256SUMS.txt'

(
  cd "$TMP_DIR"
  grep -E \
    'qinghui-0\.3\.3-linux-amd64\.tar\.gz|qinghui-tasks-skill-0\.3\.3\.tar\.gz' \
    qinghui-0.3.3-SHA256SUMS.txt > downloaded-SHA256SUMS.txt
  test "$(wc -l < downloaded-SHA256SUMS.txt)" -eq 2
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -c downloaded-SHA256SUMS.txt
  else
    shasum -a 256 -c downloaded-SHA256SUMS.txt
  fi
)

mkdir -p "$HOME/.local/bin"
tar -xzf "$TMP_DIR/qinghui-0.3.3-linux-amd64.tar.gz" -C "$TMP_DIR"
install -m 755 "$TMP_DIR/qinghui" "$HOME/.local/bin/qinghui"

mkdir -p "${CODEX_HOME:-$HOME/.codex}/skills"
tar -xzf "$TMP_DIR/qinghui-tasks-skill-0.3.3.tar.gz" \
  -C "${CODEX_HOME:-$HOME/.codex}/skills"

export PATH="$HOME/.local/bin:$PATH"
qinghui version &&
test -f "$TMP_DIR/LICENSE" &&
test -f "$TMP_DIR/THIRD_PARTY_NOTICES.md" &&
test -f "${CODEX_HOME:-$HOME/.codex}/skills/qinghui-tasks/SKILL.md"
```

macOS 使用 `qinghui-0.3.3-darwin-arm64.tar.gz` 或
`qinghui-0.3.3-darwin-amd64.tar.gz`，其余步骤相同。Linux ARM64 使用
`qinghui-0.3.3-linux-arm64.tar.gz`。

如果 Skill 使用项目级目录，也可以把压缩包解压到 `<project>/.agents/skills/`。
`~/.local/bin` 需要在该 Agent 后续会话的 `PATH` 中；可在 shell 配置里保留对应的
`export PATH`。

给 AI 的安装与登录提示词：

```text
查看 https://github.com/aaqinghui/qinghui-tasks/blob/main/tools/qinghui-cli/README.md
的「安装发布版」，按当前系统安装 qinghui CLI 和 qinghui-tasks Skill，并验证
qinghui version 与 SKILL.md 都已存在。不要拉取源码编译。
然后把 QINGHUI_API_URL 设为你的清辉服务器根地址（例如 https://tasks.example.com/qinghui），
执行 qinghui auth login begin --json，把 verificationUri 发给我完成登录。
```

## 从源码构建（开发）

```bash
cd tools/qinghui-cli
go test ./...
go build -trimpath -o bin/qinghui ./cmd/qinghui
./bin/qinghui version
./bin/qinghui calendar events --help
```

开发构建保留源码声明的版本后缀，当前为 `0.3.3-dev`。仅正式发布流水线使用对应标签注入版本。也可以直接安装到 `$GOBIN`。

```bash
go install ./cmd/qinghui
```

## 首次登录

Agent 首次使用先读取 Skill，询问服务器根地址，再发起设备登录：

```bash
qinghui auth login begin --server https://tasks.example.com --json
```

CLI 返回一次性 `verificationUri`、`userCode` 和过期时间。用户在手机浏览器打开链接，
使用已有邮箱和密码登录。登录成功即批准该设备，不需要额外确认按钮。

用户确认后，Agent 执行：

```bash
qinghui auth login finish --json
```

CLI 轮询结果，把 token 原子写入配置文件并清理待登录状态。也可以使用
`--wait` 让 CLI 等待用户完成登录。token 不会打印到输出。

不使用设备登录时，也可以显式执行：

```bash
qinghui auth register --server https://tasks.example.com \
  --email owner@example.com --display-name Owner --password-stdin
qinghui auth login --email owner@example.com --password-stdin
```

## 配置

默认配置路径：

```text
~/.config/qinghui/config.json
```

服务器部署可用 `QINGHUI_CONFIG` 指定其他路径。配置文件原子写入，权限为 `0600`；
token 与服务器 origin 绑定，换服务器不会把旧 token 发给新地址。

服务器上最小环境变量：

```env
QINGHUI_API_URL=https://tasks.example.com
```

完成设备登录后不需要手工设置 `QINGHUI_SESSION_TOKEN`。以下变量是可选覆盖：

```env
QINGHUI_SESSION_TOKEN=...
QINGHUI_TIMEZONE=Asia/Shanghai
QINGHUI_DEVICE_ID=feishu-agent-prod
QINGHUI_OUTPUT=json
QINGHUI_TIMEOUT=20s
```

优先级：

```text
命令行参数 > 进程环境变量 > --env-file 指定的文件 > 配置文件 > 默认值
```

`--env-file /etc/qinghui/agent.env` 可以加载显式指定的服务器环境文件；CLI 不会自动扫描
当前目录的 `.env`。

## 常用命令

```bash
qinghui auth status --json
qinghui auth whoami --json
qinghui auth login begin --json
qinghui auth login finish --json

qinghui task add "明天下午三点交周报 #工作 !高 提前30分钟" --json
qinghui task add --title "公司项目评审" --date 2026-11-30 --time 14:00 \
  --deadline 2026-12-02 --category work --project inbox --reminder 13:30 --json
qinghui task list --from 2026-11-29 --to 2026-12-06 --json
qinghui task show a1b2c3d4 --json
qinghui task edit a1b2c3d4 --title "新标题" --date 2026-12-01 --json
qinghui task done a1b2c3d4 --json
qinghui task done a1b2c3d4 --undo --json
qinghui task move a1b2c3d4 inbox --json
qinghui task delete a1b2c3d4 --yes --json
qinghui task list --status deleted --json
qinghui task restore a1b2c3d4 --json
qinghui task purge a1b2c3d4 --yes --json

qinghui task batch-reschedule --id a1b2c3d4 --id e5f6a7b8 \
  --date 2026-12-10 --time 09:00 --json
qinghui task batch-move --id a1b2c3d4 --id e5f6a7b8 --project work --json

qinghui project create --name "读书" --color "#123456" --json
qinghui project update list_123 --name "阅读计划" --archive --json
qinghui category create --name "工作" --color "#4772FA" --icon "💼" --json
qinghui category update cat_123 --icon "📚" --json
qinghui category delete cat_123 --yes --json
qinghui tag create --project inbox --name "发票" --color "#123456" --json
qinghui tag update tag_123 --name "报销" --json
qinghui tag delete tag_123 --yes --json
qinghui filter create --name "高优先级" --criteria-json '{"priority":"high"}' --json
qinghui filter update filter_123 --name "本周高优先级" --json
qinghui filter delete filter_123 --yes --json

# create 支持 --idempotency-key；网络超时后复用同一个键会得到同一对象 ID，不重复创建
qinghui project create --name "读书" --idempotency-key "novel-2026" --json

qinghui metadata projects
qinghui metadata categories
qinghui metadata tags

qinghui config path
qinghui config show
qinghui doctor --json
```

自然语言任务只能使用文本模式；结构化参数必须使用 `--title`，两种模式不能混用。
结构化 `--dry-run` 只在客户端生成请求预览，不会写入服务端。

### 只读外部日历

先运行 `qinghui calendar events --help`，确认帮助中有该子命令和 `--from`、`--to`、`--query` 等选项。若命令不存在，继续用 `task list` 查询清辉任务，只报告已查到的范围。支持此命令的版本还可以单独读取订阅日程。

```bash
qinghui calendar events --from 2026-11-29 --to 2026-12-06 --json
qinghui calendar events --query 飞书 --limit 20 --json
```

支持外部日程的 `task list --json` 同时包含 `tasks` 和 `externalEvents`。先读 `external.status`，缺少状态或状态非 `ok` 时不能断言该时间段没有外部日程。外部日程只读。

### 任务字段

结构化 `task add` / `task edit` 支持服务端已有的扩展字段：

```bash
qinghui task add --title "发布检查" \
  --checklist-item "跑单测" --checklist-item "打标签" \
  --parent task_parent_123456 \
  --kanban-status doing \
  --sort-order 1024 \
  --task-timezone Asia/Shanghai \
  --all-day --json
```

- `--checklist-item` 可重复，所有项初始为未完成；`--checklist-json` 接受
  `[{"id":"...","title":"...","completed":true}]`，两者互斥。`edit` 传入空数组可清空清单项。
- `--parent` 设置父任务；`edit --clear-parent` 清除。
- `--kanban-status` 写入看板列值；`edit --clear-kanban-status` 清除。
- `--sort-order` 为非负整数；非法值在本地报用法错误。
- `--task-timezone` 是任务级 IANA 时区，与全局 `--timezone` 不同；非法时区在本地报错。
- `--all-day` 设置全天；`edit --clear-all-day` 取消全天。

### 最近删除与批量

- `task list --status deleted` 返回最近删除任务；`task restore <id>` 恢复；
  `task purge <id> --yes` 彻底删除，缺少 `--yes` 直接报用法错误。
- `task batch-reschedule` 和 `task batch-move` 逐条读取当前版本再写入。单条失败不中断其余
  任务，JSON 输出同时包含 `updated` 和 `failed`；有失败时退出码非 0（版本冲突为 5）。
- 批量命令不新增服务端批量端点，复用现有单任务接口。

### 元数据写入

`project`、`category`、`tag`、`filter` 命令组写入服务端元数据。更新和删除先读取当前版本，
并在请求中带 `baseVersion`/`version`；服务端返回 409 时退出码为 5。删除类命令必须带
`--yes`。分类仍有未删除任务引用时，服务端返回 `CATEGORY_IN_USE`。

`project update` 不带 `--name` 时沿用当前名称；`--archive` 与 `--unarchive` 互斥。
`filter` 的 `--criteria-json` 必须是 JSON 对象。

## Agent 使用约定

- 所有创建请求尽量传 `--idempotency-key`，网络重试复用同一个 key。
- 机器解析使用 `--json`；诊断和提示写 stderr，结果写 stdout。
- 退出码：`0` 成功、`2` 参数错误、`3` 未登录、`4` 不存在、`5` 冲突、`6` 限流、
  `7` 网络或超时、`8` 服务端校验失败、`1` 未知内部错误。
- 日期或时间含糊时先用自然语言 `--dry-run`，不要自行猜测。
- 不要向用户索要密码或 token；首次登录发送一次性设备链接。

## 管理后台

管理后台不是 CLI 的一部分。服务端提供 `/admin` 和 `/admin/api/v1/*`，覆盖实例总览、
注册情况、用户和 CLI 调用审计。CLI 会发送稳定请求头，供后台识别调用来源。
