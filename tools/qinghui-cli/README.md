# qinghui CLI

供人和 Agent 使用的清辉清单命令行。CLI 使用 Go + Cobra，通过清辉服务器 HTTP API
读写任务；不创建本地任务数据库，不依赖 Python。

维护、版本和 GitHub Release 流程见
[`docs/AGENT_RELEASE_RUNBOOK.md`](../../docs/AGENT_RELEASE_RUNBOOK.md)。

## 安装发布版

CLI 和 Codex Skill 是两个独立交付物。发布资产位于
[`qinghui-cli-v0.3.0`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.0)。

仓库公开后可直接下载。若 `gh` 尚未登录或遇到 GitHub API 限流，可先执行 `gh auth login`，
或设置具有公开仓库读取权限的 `GH_TOKEN`。下面的命令同时安装 CLI 和 Skill：

```bash
TMP_DIR="$(mktemp -d)"
gh release download qinghui-cli-v0.3.0 \
  --repo aaqinghui/qinghui-tasks \
  --dir "$TMP_DIR" \
  --pattern 'qinghui-0.3.0-linux-amd64.tar.gz' \
  --pattern 'qinghui-tasks-skill-0.3.0.tar.gz' \
  --pattern 'qinghui-0.3.0-SHA256SUMS.txt'

(
  cd "$TMP_DIR"
  grep -E \
    'qinghui-0\.3\.0-linux-amd64\.tar\.gz|qinghui-tasks-skill-0\.3\.0\.tar\.gz' \
    qinghui-0.3.0-SHA256SUMS.txt > downloaded-SHA256SUMS.txt
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -c downloaded-SHA256SUMS.txt
  else
    shasum -a 256 -c downloaded-SHA256SUMS.txt
  fi
)

mkdir -p "$HOME/.local/bin"
tar -xzf "$TMP_DIR/qinghui-0.3.0-linux-amd64.tar.gz" -C "$TMP_DIR"
install -m 755 "$TMP_DIR/qinghui" "$HOME/.local/bin/qinghui"

mkdir -p "${CODEX_HOME:-$HOME/.codex}/skills"
tar -xzf "$TMP_DIR/qinghui-tasks-skill-0.3.0.tar.gz" \
  -C "${CODEX_HOME:-$HOME/.codex}/skills"

export PATH="$HOME/.local/bin:$PATH"
qinghui version
test -f "${CODEX_HOME:-$HOME/.codex}/skills/qinghui-tasks/SKILL.md"
```

`qinghui-cli-v0.3.0` 是加入 MIT 许可证前发布的既有资产。公开前应重建该版本并附带
`LICENSE`/`THIRD_PARTY_NOTICES.md`，或发布 0.3.1 后把上面的版本号和资产名一起更新。

macOS 使用 `qinghui-0.3.0-darwin-arm64.tar.gz` 或
`qinghui-0.3.0-darwin-amd64.tar.gz`，其余步骤相同。Linux ARM64 使用
`qinghui-0.3.0-linux-arm64.tar.gz`。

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
go build -trimpath -ldflags="-s -w -X main.version=0.3.0" -o bin/qinghui ./cmd/qinghui
```

也可以直接安装到 `$GOBIN`：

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

qinghui metadata projects
qinghui metadata categories
qinghui metadata tags

qinghui config path
qinghui config show
qinghui doctor --json
```

自然语言任务只能使用文本模式；结构化参数必须使用 `--title`，两种模式不能混用。
结构化 `--dry-run` 只在客户端生成请求预览，不会写入服务端。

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
