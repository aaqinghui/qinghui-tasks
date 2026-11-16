# qinghui CLI

供人和 Agent 使用的清辉清单命令行。仅依赖 Python 标准库，通过 HTTP API
读写任务，适合放进 Codex Skill、cron 或快捷脚本。

## 安装

```bash
cd tools/qinghui-cli
python3 -m pip install -e .
```

## 登录

首次使用先在目标服务器注册或登录。CLI 会把会话令牌写入
`~/.config/qinghui/config.json`，权限尝试设为 `600`：

```bash
qinghui --base-url https://tasks.example.com register \
  --email owner@example.com --display-name Owner

qinghui --base-url https://tasks.example.com login \
  --email owner@example.com

qinghui whoami
qinghui logout
```

也可以显式传入会话：

```bash
export QINGHUI_API_URL="https://tasks.example.com"
export QINGHUI_SESSION_TOKEN="登录后得到的会话令牌"
export QINGHUI_TIMEZONE="Asia/Shanghai"
```

不建议把令牌写进 shell 历史；日常使用 `qinghui login` 即可。配置文件格式：

```json
{
  "baseUrl": "https://tasks.example.com",
  "token": "登录会话令牌",
  "lastEmail": "owner@example.com"
}
```

配置文件包含会话令牌，权限应设为 `600`。`QINGHUI_API_URL` 和
`QINGHUI_SESSION_TOKEN` 只用于自动化环境。

## 用法

```bash
qinghui login
qinghui whoami
qinghui add "明天下午三点交周报 #工作 !高 提前30分钟"
qinghui add --title "公司项目评审" --date 2026-11-20 --time 14:00 --category work
qinghui list
qinghui list --from 2026-11-13 --to 2026-11-20
qinghui done a1b2c3d4
qinghui done a1b2c3d4 --undo
qinghui move a1b2c3d4 inbox
qinghui --json list
```

自然语言 `add` 走 `/v1/agent/commands`；结构化参数走 `/v1/tasks`。Agent
批量创建时应传 `--idempotency-key`，避免重试产生重复任务。

删除是软删除，并且必须传 `--yes`，避免 Agent 误删。
