---
name: qinghui-tasks
description: "Create, inspect, complete, or move Qinghui Tasks schedules through the qinghui CLI when the user asks an agent to add an event or review their personal schedule."
---

# 清辉日程

通过清辉清单 CLI 操作用户自己的任务服务器。适用于“帮我明天下午三点建个日程”、
“看看这周安排”“把任务移到我自己的清单”等请求。不要用这个 skill 管理第三方
日历或滴答清单账号。

## 1. 准备

先确认 CLI：

```bash
command -v qinghui
```

如果没有安装，在清辉清单仓库根目录使用仓库内版本：

```bash
PYTHONPATH="$PWD/tools/qinghui-cli" python3 -m qinghui_cli --help
```

下面示例用 `qinghui` 表示实际命令。首次使用先让用户登录自己的清辉服务器：

```bash
qinghui --base-url https://tasks.example.com login
qinghui --json whoami
```

登录会把会话令牌保存到用户配置目录。自动化环境也可设置 `QINGHUI_API_URL` 和
`QINGHUI_SESSION_TOKEN`，但不要把令牌打印或写入回答。用户没有提供服务器地址或还没有
登录时，先说明需要登录，不要猜测。

## 2. 新建日程

中文相对日期优先使用服务的自然语言解析：

```bash
INTENT='明天下午三点交周报 #工作 !高'
if command -v sha256sum >/dev/null 2>&1; then
  HASH="$(printf '%s' "$INTENT" | sha256sum)"
else
  HASH="$(printf '%s' "$INTENT" | shasum -a 256)"
fi
KEY="codex-$(printf '%s' "$HASH" | cut -c1-16)"
qinghui --json add "$INTENT" --idempotency-key "$KEY"
```

需要明确分类、清单或提醒时使用结构化参数：

```bash
qinghui --json add \
  --title "公司项目评审" \
  --date 2026-11-20 \
  --time 14:00 \
  --category work \
  --project inbox \
  --tag 公司 \
  --priority high \
  --reminder 13:30 \
  --idempotency-key codex-review-20261120
```

类别约定：公司/工作使用 `work`，学校/学习使用 `study`，个人/生活使用 `life`。
项目 ID 不确定时先用 `qinghui metadata` 读取，不要编造。

日期或时间含糊时先 dry-run：

```bash
qinghui --json agent "月底前提交材料" --dry-run
```

常见表达“明天/后天/下周一/月底/下午三点”不需要反问。只有在既没有日期语义、
又无法从上下文确定时才问用户。

## 3. 查询与修改

```bash
qinghui --json list
qinghui --json list --from 2026-11-13 --to 2026-11-20
qinghui --json list --project inbox --category work
qinghui --json done <task-id>
qinghui --json done <task-id> --undo
qinghui --json move <task-id> <project-id>
```

`done`、`move` 是用户明确要求时才执行。`delete` 是破坏性操作，必须得到明确的
“删除”指令，并且命令要带 `--yes`；不要根据“清理一下”推断删除。

## 4. 幂等与重试

- 同一个创建意图的所有重试必须复用同一个 `--idempotency-key`。
- 批量创建时每个任务使用独立 key；部分失败后用原 key 重跑，避免重复。
- 命令返回 `已存在：...` 视为幂等成功，不要再创建一次。

## 5. 结果确认

使用 `--json` 解析返回值，向用户简短报告标题、日期、时间、项目和任务短 ID。
Android 客户端会在冷启动、回到前台、任务变化或后台同步时拉取服务器数据；
不要声称用户已经“在手机上看到”，除非用户确认或你实际检查了设备。

遇到 401/403 时提示重新运行 `qinghui login`；网络失败时保留原意图和 idempotency key，
不要改成无 key 的重试。
