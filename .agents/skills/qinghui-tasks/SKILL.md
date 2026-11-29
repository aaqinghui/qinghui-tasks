---
name: qinghui-tasks
description: "Create, inspect, complete, or move Qinghui Tasks schedules through an installed qinghui CLI when the user asks an agent to add an event, review their schedule, or manage their personal Qinghui account. Do not use to install the CLI or this skill."
---

# 清辉日程

通过清辉清单 CLI 操作用户自己的任务服务器。适用于“帮我明天下午三点建个日程”、
“看看这周安排”“把任务移到我自己的清单”等请求。不要用这个 skill 管理第三方
日历或滴答清单账号。

## 1. 检查 CLI 和登录状态

先确认 CLI 已安装：

```bash
qinghui version
```

如果命令不存在，停止当前任务，让用户按仓库 `tools/qinghui-cli/README.md` 的
「安装发布版」同时安装 CLI 和本 Skill。不要根据本 Skill 猜测安装步骤，也不要为了
安装克隆仓库或编译源码。

然后检查登录：

```bash
qinghui auth status --json
```

根据 `authenticated`、`server` 和配置结果决定下一步。服务器地址已由
`QINGHUI_API_URL` 或现有配置提供时，不要重复询问。

## 2. 首次设备登录

用户没有服务器地址时，只问：

> 你的清辉清单服务器根地址是什么？例如 `https://tasks.example.com`。

不要猜测地址，不要索要密码或 token。地址确认后执行：

```bash
qinghui auth login begin --server https://tasks.example.com --json
```

把返回的 `verificationUri` 原样发给用户，并告诉他用自己账号登录。用户登录成功即
授权该设备，不需要再点确认按钮。收到用户完成登录的回复后执行：

```bash
qinghui auth login finish --json
```

CLI 会轮询结果并把 token 写入配置文件。确认登录后继续执行用户原来的请求。
如果 `finish` 返回 `status: pending`，告诉用户尚未完成，不要重复创建任务。

## 3. 新建日程

中文相对日期优先使用自然语言：

```bash
qinghui --json task add "明天下午三点交周报 #工作 !高"
```

重试或 Agent 批量创建时，必须使用同一创建意图的稳定 key：

```bash
qinghui --json task add "明天下午三点交周报 #工作 !高" \
  --idempotency-key "feishu:${MESSAGE_ID}"
```

需要明确字段时使用结构化参数：

```bash
qinghui --json task add \
  --title "公司项目评审" \
  --date 2026-11-30 \
  --deadline 2026-12-02 \
  --time 14:00 \
  --category work \
  --project inbox \
  --tag 公司 \
  --priority high \
  --reminder 13:30 \
  --idempotency-key "feishu:${MESSAGE_ID}"
```

类别约定：公司/工作使用 `work`，学校/学习使用 `study`，个人/生活使用 `life`。
项目 ID 不确定时先运行 `qinghui metadata projects`。

自然语言和结构化参数不能混用。日期或时间含糊时先 dry-run：

```bash
qinghui --json task add "月底前提交材料" --dry-run
```

## 4. 查询

```bash
qinghui --json task list
qinghui --json task list --from 2026-11-29 --to 2026-12-06
qinghui --json task list --status open --project inbox --category work
qinghui --json task show <task-id>
```

任务列表达到 limit 时 CLI 会在 stderr 提示可能被截断。不要声称已经列出全部，除非
用更精确的日期范围或完整 ID 核实。

## 5. 修改和完成

```bash
qinghui --json task edit <task-id> --title "新标题"
qinghui --json task edit <task-id> --date 2026-12-01 --time 09:30
qinghui --json task done <task-id>
qinghui --json task done <task-id> --undo
qinghui --json task move <task-id> <project-id>
```

`done`、`edit`、`move` 只在用户明确要求时执行。`delete` 是破坏性操作，必须得到
用户明确的删除指令，并且带 `--yes`：

```bash
qinghui --json task delete <task-id> --yes
```

不要根据“清理一下”推断删除。

## 6. 幂等和失败处理

- 同一个创建意图的所有重试必须复用同一个 `--idempotency-key`。
- 网络失败或超时后，保留原意图和 key，再重试；不要生成新 key。
- 命令返回 `replayed: true` 或 `已存在：...` 时，不要再创建一条。
- 401/403 时重新检查 `qinghui auth status --json`，必要时重新发起设备登录。
- 409 是版本冲突，不要静默覆盖；重新查询任务后再决定。
- 终端输出中的 token 不允许转发到聊天、日志或用户可见回答。

## 7. 结果确认

使用 `--json` 解析结果，向用户简短报告标题、日期、时间、项目和任务短 ID。
Android 客户端会在冷启动、回到前台、任务变化或后台同步时拉取服务器数据；
不要声称用户已经“在手机上看到”，除非用户确认或你实际检查了设备。

服务器首次登录后只需要配置服务器地址；token 由 CLI 自动保存。若使用自动化环境，
可以设置 `QINGHUI_API_URL`，并让 CLI 使用配置文件中的会话。
