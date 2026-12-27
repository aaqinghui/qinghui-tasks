---
name: qinghui-tasks
description: "Create, inspect, complete, move, restore, purge, batch-reschedule, or batch-move Qinghui Tasks schedules, read subscribed ICS/WebCal/CalDAV external calendars, and manage lists/categories/tags/filters through an installed qinghui CLI. Use when an agent is asked to add an event, review a schedule, check external calendar events, manage a personal Qinghui account, or clean up recently deleted tasks. Do not use to install the CLI or this skill."
---

# 清辉日程

通过清辉清单 CLI 操作用户自己的任务服务器。适用于“帮我明天下午三点建个日程”、
“看看这周安排”“把任务移到我自己的清单”等请求。不要用这个 skill 管理第三方
日历订阅或滴答清单账号。支持外部日历的 CLI 可通过 `qinghui task list` 同时返回清辉任务和
已订阅的外部日程；外部日程只读，不能修改、完成或删除。

## 1. 检查 CLI 和登录状态

先确认 CLI 已安装：

```bash
qinghui version
```

如果命令不存在，停止当前任务，让用户按仓库 `tools/qinghui-cli/README.md` 的
「安装发布版」同时安装 CLI 和本 Skill。不要根据本 Skill 猜测安装步骤，也不要为了
安装克隆仓库或编译源码。

查询外部日程前，用 `qinghui calendar events --help` 确认本机有该子命令和所需选项。0.3.3 发布包没有该命令。若不可用，仍可查询清辉任务，明确告知外部日历未核验。不要仅凭仓库示例或开发版版本号判断已安装的能力。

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

需要清单项、父子任务、看板状态、手动排序、任务级时区或全天时：

```bash
qinghui --json task add \
  --title "发布检查" \
  --checklist-item "跑单测" \
  --checklist-item "打标签" \
  --parent <parent-task-id> \
  --kanban-status doing \
  --sort-order 1024 \
  --task-timezone Asia/Shanghai \
  --all-day
```

农历重复使用 `--repeat-lunar MM-DD`：

```bash
qinghui --json task add --title "奶奶生日" --date 2026-12-10 --repeat-lunar 11-02
```

`--checklist-item` 可重复，也可用 `--checklist-json '[{"title":"跑单测","completed":true}]'`
一次性给出状态，两者不能同时使用。`--task-timezone` 是任务级时区，不要和全局
`--timezone` 混用。

自然语言和结构化参数不能混用。日期或时间含糊时先 dry-run：

```bash
qinghui --json task add "月底前提交材料" --dry-run
```

## 4. 查询

用户问“最近的日程”“这周安排”或会议时，执行一次 `task list`。先读取清辉任务，再检查是否返回 `externalEvents` 和 `external.status`。缺少外部信息时只确认任务结果，不能据此推断没有外部日程。

```bash
qinghui --json task list --from 2026-11-29 --to 2026-12-06
```

`externalEvents` 的每个条目带 `readOnly: true`、`sourceName`、`calendarName`、
`startDate`、`startTime` 等字段。回答时把任务和外部日程合并成一条时间线，并标出
外部日程来源；外部日程不是待办任务，不要计入任务完成率。外部日程 ID 以
`external::` 开头，不能传给 `task edit`、`task done`、`task move`、`task delete`
等写命令。

`task list` 的 JSON 还包含 `external.status`。只有 `status` 为 `ok` 时才能确认
外部日历可用；`not_configured`、`syncing`、`error`、`unsupported`、`cache_miss`
要如实告诉用户，不能改口说“没有外部日程”。旧服务器不支持外部日程时会返回
`unsupported`，任务结果仍然可用。

```bash
qinghui --json task list
qinghui --json task list --status open --project inbox --category work
qinghui --json task show <task-id>
# 仅在本机支持该子命令时执行
qinghui --json calendar events --query 飞书 --limit 20
```

`calendar events` 只查外部日程，用于用户明确要求“只看外部日历”或排查订阅；
它不是查询日程的必需步骤。任务列表达到 limit 时 CLI 会在 stderr 提示可能被截断。
不要声称已经列出全部，除非用更精确的日期范围或完整 ID 核实。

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

`edit` 清除扩展字段：

```bash
qinghui --json task edit <task-id> --clear-parent
qinghui --json task edit <task-id> --clear-kanban-status
qinghui --json task edit <task-id> --clear-all-day
```

### 最近删除

```bash
qinghui --json task list --status deleted
qinghui --json task restore <task-id>
qinghui --json task purge <task-id> --yes
```

`restore` 只恢复最近删除的任务。`purge` 是彻底删除，不可恢复，必须得到用户明确指令并
带 `--yes`；不要自行推断。

### 批量改期和移动

```bash
qinghui --json task batch-reschedule --id <task-id> --id <task-id> \
  --date 2026-12-10 --time 09:00
qinghui --json task batch-move --id <task-id> --id <task-id> --project <project-id>
```

批量命令逐条处理，部分失败不会中断其余任务。结果同时包含 `updated` 和 `failed`；
有失败时退出码非 0，必须逐条报告失败原因，不能只说“全部成功”。

### 清单、分类、标签和筛选器

```bash
qinghui --json project create --name "读书" --color "#123456"
qinghui --json project update <project-id> --name "阅读计划" --archive
qinghui --json category create --name "工作" --color "#4772FA" --icon "💼"
qinghui --json category update <category-id> --icon "📚"
qinghui --json category delete <category-id> --yes
qinghui --json tag create --project <project-id> --name "发票" --color "#123456"
qinghui --json tag update <tag-id> --name "报销"
qinghui --json tag delete <tag-id> --yes
qinghui --json filter create --name "高优先级" --criteria-json '{"priority":"high"}'
qinghui --json filter update <filter-id> --name "本周高优先级"
qinghui --json filter delete <filter-id> --yes
```

`project/category/tag/filter create` 都支持 `--idempotency-key`；超时或断线重试时复用同一个键，会得到同一对象 ID 和 mutation，不会重复创建。

写入类元数据命令先读取当前版本再提交；409 表示版本冲突，不要静默覆盖。删除类命令必须
带 `--yes`。分类仍有任务使用时服务端返回 `CATEGORY_IN_USE`，需要先移动或清理任务。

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
