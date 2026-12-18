# 清辉清单数据模型

本文定义客户端与服务端共享的领域语义。Android 当前使用 SQLite；服务器使用
Go + GORM，生产推荐 MySQL 8.0+，开发可使用 SQLite。字段命名规则：
数据库 `snake_case`，JSON/API `camelCase`。

## 1. 核心标识与时间

- `id`：字符串，推荐 UUIDv7/ULID；保留现有 `reminder_*` 兼容。
- `user`：账号主体，邮箱唯一，密码只保存 bcrypt 哈希。
- `workspace_id`：数据隔离边界；每个用户当前拥有一个自动创建的个人工作区。
- `workspace_member`：用户与工作区成员关系，为后续邀请和多工作区预留。
- `auth_session`：设备登录会话；数据库只保存令牌 SHA-256 哈希。
- `device_id`：安装级稳定标识，不上传硬件指纹。
- `version`：单实体乐观锁版本，从 1 递增。
- `revision`：workspace 级单调递增同步序号。
- `created_at`、`updated_at`、`deleted_at`：UTC。
- 业务日期：`DATE`；墙上时间：`TIME`；时区：IANA 字符串。

## 2. 关系概览

```text
workspace
  ├─ workspace_member -> user
  ├─ project_folder (self parent)
  │    └─ project
  │         ├─ kanban_column
  │         └─ tag
  ├─ category
  ├─ saved_filter
  └─ task (self parent)
       ├─ checklist_item
       ├─ reminder
       ├─ task_tag
       ├─ recurrence_rule
       └─ occurrence_override

user -> auth_session
workspace -> sync_change (oplog)
```

项目、分类、文件夹和看板列使用 `(workspace_id, id)` 复合主键，因此不同用户可以同时
拥有 `inbox`、`work`、`study`、`life` 等默认 ID。任务、标签、筛选器和同步日志使用
全局唯一 ID，并始终按 `workspace_id` 过滤。

## 3. 任务字段

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | string | 任务稳定 ID |
| `workspace_id` | string | 工作区 |
| `parent_id` | string? | 父任务，禁止跨工作区 |
| `project_id` | string | 默认 `inbox` |
| `category_id` | string? | 分类 |
| `kanban_column_id` | string? | 看板列 |
| `title` | string | 1–500 字符 |
| `note` | text | 备注 |
| `url` | string? | 网页链接 |
| `priority` | enum | `none/low/medium/high` |
| `pinned` | bool | 是否置顶；默认 `false`，重复实例继承系列值 |
| `status` | enum | `open/completed/cancelled` |
| `due_date` | date? | 开始/计划日期 |
| `due_time` | time? | 开始/提醒墙上时间 |
| `end_date` | date? | 结束日期 |
| `end_time` | time? | 结束时间 |
| `timezone` | string | IANA 时区，默认设备创建时区 |
| `all_day` | bool | 无具体时间 |
| `completed_at` | timestamp? | 完成时刻 |
| `sort_order` | bigint | 手动排序 |
| `version` | bigint | 乐观锁 |
| `updated_by` | string | device/user id |
| `created_at` / `updated_at` / `deleted_at` | timestamp | UTC |
| `purged_at` | timestamp? | 已从最近删除和普通列表隐藏；记录仍保留 |

兼容映射：

| Android/兼容字段 | 服务端字段 |
| --- | --- |
| `date` | `due_date` |
| `time` | `due_time` |
| `kanbanStatus` | `kanban_column_id` |
| `kanbanStatus == abandoned` | `status == cancelled` |
| `completed` | `status == completed` |
| `repeat` | `recurrence_rule` |
| `sort` | `sort_order` |

任务状态映射是双向的：服务端 `status=cancelled` 拉取到两端后写入本地“放弃”
（Android `kanbanStatus=abandoned`，鸿蒙同一值），`completed=false`；本地放弃状态推送为
`status=cancelled`。`status=completed` 或 `completed=true` 的任务始终先按已完成处理，
不会被当成放弃。

任务的 `timezone` 与 `allDay` 是任务级本地字段：新建任务取设备 IANA 时区，`allDay` 由是否
存在开始或结束时间推导；编辑任务时保留原 `timezone`，只有改时间时才更新 `allDay`；HTTP
拉取采用服务端值，旧服务端缺失时回退推导。Android SQLite v20 与鸿蒙 RDB v15 为旧行补空
时区和未知 `all_day` 哨兵，读取时按旧时间推导，升级不丢数据。JSON 备份和 S3 读写这两个字段。

可选交付日期 `deadlineDate`、每日计划有序引用、模板相对日和恢复语义见[个人计划与清单整理](https://github.com/aaqinghui/qinghui-tasks/blob/main/docs/adr/0002-personal-planning.md)。

### 鸿蒙旧数据的排序与外观

鸿蒙 RDB v13 以 epoch 毫秒保存任务创建时间。首次新建写入，后续编辑保留。有可信远端创建时间的旧任务可以补回；无法确认的旧记录用 0，按创建时间排序时位于已知时间之后。清单自选颜色保存在 v11 新增的本地字段，v13 增加回收站隐藏时间 `purged_at`，v15 增加任务 `timezone`/`all_day`、清单 `sort`/`folder_id` 和 `project_folders` 表，备份可往返。已应用的本机配色优先于后续只带名称的清单写入回执。

### 清单内手动排序

同一工作区内，手动顺序属于任务所在的清单，只在具体清单（含收集箱）的手动排序视图使用。
先分开未完成与已完成任务，每个分区内先显示置顶任务。父子层级在同一清单、完成状态和置顶
状态内展开。跨分区子任务在自己的分区作为根展示，原 `parent_id` 保留。例如未置顶根任务
`a=1024, p=2048` 和 `p` 的置顶子任务 `c` 应显示为 `c, a, p`。
在同一可拖动分组内，非零 `sort_order` 按数值升序排列，
同值按任务 ID 的 UTF-16 码元升序排列。零表示尚未手动排列，统一置于末尾，再按相同的 ID 规则排序。
例如 `a=2048, b=0, c=1024` 显示为 `c, a, b`。日期、优先级等视图沿用各自的排序。

新顺序值取正的 JavaScript 安全整数，可以按 1024 留出间距。相邻位置留有空隙时，只需写入被
移动的任务。首次编排或空隙耗尽时，可以在同一事务内重排该组，只标记实际发生变化的任务。
新建和移入另一清单的任务默认取零。SQLite/RDB 升级时为旧行填零，JSON 备份任务字段为
`sortOrder`，读取旧备份时兼容 `sort`，两个字段都缺失时取零。旧同步兼容 JSON 沿用 `sort`。

## 4. 元数据

### Android 本地存储

Android 数据库 v21 起把清单、分类、标签、看板列、项目文件夹和保存的筛选器存入
`qinghui_tasks.db` 的 `metadata_*` 表。首次升级在同一事务中从旧
`task_projects`、`task_categories`、`task_kanban_statuses`、`project_folders`、
`task_filters` 回填，并写入 `metadata_backfill_v1` 标记；重复启动不会重复插入。
旧 SharedPreferences 只用于这次回填，不再作为事实源。HarmonyOS 使用
RelationalStore 的对应表。

Android 数据库 v22 为 `tasks` 增加 `updated_by` 和 `local_version`：前者保存最后一次
服务端写入设备，用于识别本机回声；后者是本地编辑计数，升级时用 `server_version`
回填旧行。`updated_by` 参与同步冲突判定，`local_version` 还用于完成撤销守卫；
两者随备份保留，但不发送给服务端。

### agent_operations（移动端本地）

Android SQLite 与 HarmonyOS RelationalStore 都保存助手工具操作记录：
`id`（operationId）、`tool`、`status`（PENDING/DONE）、`task_id`、`expected_version`、
`intent_json`、`result_json`、`error`、`created_at`、`updated_at`。它只用于本地幂等和
崩溃恢复：工具执行前写 PENDING，成功后写 DONE；重放时先读该记录，再按当前任务状态或
稳定对象 ID 对账。该表不进入 HTTP/S3 同步，账号切换时随本地数据清理。

### project

`id`, `workspace_id`, `folder_id`, `name`, `color`, `icon`, `sort_order`,
`archived`, `version`, 时间戳。

约束：`inbox` 不可删除；项目删除后任务迁移到 inbox，不删任务。

客户端生成的清单 ID 在所属工作区内稳定，普通清单可以先于任何任务创建。首次写入版本为 1，之后每次有效改名、颜色变化或归档状态变化递增版本。名称、颜色和归档变化与同工作区任务共享 revision 序列。A4 服务端按工作区记录清单写入回执，保留原请求意图、原始编辑时间及已确认的名称、颜色、归档状态、版本和 revision，用于断线重试。细节见 `docs/API.md`。

两端清单都保留服务端的 `sortOrder` 与 `folderId`，列表按 `sort_order`、名称排序。手机端不提供文件夹管理入口，但 metadata 拉取、备份导出/导入和 S3 合并必须保留 `folder_id` 与 `project_folders`，不能因为本端没有编辑入口而清空其他设备写入的文件夹。

### project_folder

`id`, `workspace_id`, `parent_id`, `name`, `icon`, `sort_order`,
`collapsed`, `version`, 时间戳。禁止文件夹循环引用。

### category

`id`, `workspace_id`, `name`, `color`, `icon`, `sort_order`, `version`,
时间戳。删除分类前将引用任务迁移到默认分类。

### saved_filter

`id`, `workspace_id`, `name`, `criteria_json`, `version`, 时间戳。筛选器是命名查询条件，
不是任务容器；删除使用 tombstone，客户端按 `updatedAt` 和 `version` 合并。

安卓的系统视图由固定键或分类 ID 派生。命名筛选器的改名和条件更新沿用稳定 ID 并增加版本，删除继续写入 tombstone。侧栏显示偏好存于本地当前工作区，独立于同步的筛选条件。切换账号清理本地工作区时同时清理这些偏好。

### tag

`id`, `workspace_id`, `project_id`, `name`, `color`, `version`, 时间戳。
同一项目内名称不区分大小写唯一。删除写 tombstone、递增版本并保留所属清单；
活动 metadata 只返回未删除标签，organizer 变更返回删除状态。

### kanban_column

`id`, `workspace_id`, `project_id`, `name`, `color`, `icon`, `is_fixed`,
`sort_order`, `version`, 时间戳。项目内 `(project_id,id)` 唯一。

### organizer_backup

手动备份和 S3 的 organizer 数据统一使用 `[{kind,id,data}]`；`kind` 为 `dayPlan`、
`listTemplate` 或 `boardColumns`。为兼容旧 HarmonyOS 文件，读取端同时接受
`dayPlans`、`listTemplates`、`boardColumns` 三组 `[{id,data}]`，按 `(kind,id)` 合并去重。
S3 写回时重新生成统一字段，不能丢掉其他设备已有条目。

## 5. 子实体

### checklist_item

`id`, `task_id`, `title`, `completed`, `sort_order`, `created_at`,
`updated_at`。写入任务时作为聚合根的一部分校验。

### reminder

`id`, `task_id`, `occurrence_date`, `trigger_time`, `timezone`, `note`,
`delivered_at`, `created_at`, `updated_at`。
普通任务 `occurrence_date` 为空；重复实例使用原始实例日。

### recurrence_rule

`id`, `task_id`, `type` (`daily/weekly/monthly/yearly/yearly_lunar/custom/ebbinghaus`),
`interval`, `week_days_json`, `month_days_json`, `months_json`,
`end_type`, `end_date`, `end_count`, `timezone`, `config_json`。
保留 `config_json` 兼容旧版未归一化字段，但通用规则使用显式列。

`yearly_lunar` 按农历年重复，使用 `lunarMonth`（1–12）、`lunarDay`（1–30）和
`lunarLeap`（锚点是否闰月），`interval` 以农历年为单位；不得同时写 `months` /
`monthDays`，避免旧客户端按公历每年展开。`dueDate` 仍是第一次实例的公历日期。

Android 当前将同一规则与实例覆盖保存在 `tasks.repeat_json`，并原样映射到
服务端 `repeat`。数据库只保存系列模板，日/周/月/日历视图在查询区间内动态
投影实例；不得为未来 200 周预先创建数百条 `tasks` 行。单次完成、跳过和编辑
分别写入 `instances` 与 `excludeDates`。
当前服务端实际使用 `tasks.repeat_json` 存储这组 JSON；上文的规范化
`recurrence_rule` / `occurrence_override` 表是后续演进目标，不是现成可用表。

### occurrence_override

`id`, `task_id`, `occurrence_date`, `title`, `note`, `date`, `time`,
`end_date`, `end_time`, `reminder_times_json`, `completed`, `skipped`,
`version`, `updated_at`。一个任务一个实例日唯一。

### external_subscriptions / external_calendars

外部日历是独立于任务的只读领域，不与 `task` 共用表：

| 表 | 关键字段 |
| --- | --- |
| `external_subscriptions` | `id`, `workspace_id`, `kind` (`ics/caldav`), `name`, `url`, `username`, `secret_enc`, `color`, `enabled`, `status`, `last_error`, `last_synced_at` |
| `external_calendars` | `id`, `subscription_id`, `remote_id`, `name`, `description`, `color`, `enabled`, `read_only` |
| `external_events` | `id`, `calendar_id`, `uid`, `recurrence_id`, `etag`, `summary`, `description`, `location`, `start_at`, `end_at`, `all_day`, `timezone`, `rrules`, `rdates`, `exdates`, `status`, `url` |

`external_events` 只保存系列主记录和 `RECURRENCE-ID` 例外，不保存未来数百周的实例行。
查询 `/external-events?from&to` 时按窗口展开。客户端在独立 SQLite 数据库
`qinghui_external_calendars.db` 缓存订阅和最近窗口的展开结果，不把事件写入任务表。

Agent 读取层可以把外部日程以 `task_list.externalEvents` / `task_get.externalEvent`
只读投影给模型；投影不落库、不产生任务 `version`/`operationId`/审批，也不改变上述
存储隔离和任务同步语义。

`external_subscriptions.color` 是用户在客户端编辑的来源显示色覆盖值。订阅色变化时，
服务器同步更新所属 `external_calendars.color`，查询外部日程时再投影为
`calendarColor`。后续刷新把订阅色优先于上游日历自带色，因此不会覆盖用户选择。

CalDAV/ICS 的订阅 URL 和凭据只加密保存在服务器，使用 `QINGHUI_SECRET_KEY`
派生的 AES-GCM 密钥；客户端永远不接收已保存密码。

## 6. 同步与鉴权

### sync_change

append-only oplog：

`revision`, `workspace_id`, `entity_type`, `entity_id`, `operation`,
`payload_json`, `entity_version`, `actor_id`, `device_id`, `created_at`。
`revision` 在 workspace 内唯一且单调递增。

### mutation_receipt

`mutation_id`, `workspace_id`, `device_id`, `revision`, `created_at`。
用于幂等重试，至少保留 90 天。

### users

`id`, `email`, `display_name`, `password_hash`, `status`, `instance_role`,
`last_login_at`, `created_at`, `updated_at`。邮箱统一小写并建立唯一索引；
`password_hash` 使用 bcrypt cost 12；`status` 为 `active` 或未来的禁用状态；
`instance_role` 为 `user` 或 `admin`，表示实例级角色，不与工作区成员角色混用。

### workspace_members

`workspace_id`, `user_id`, `role`, `created_at`, `updated_at`，主键
`(workspace_id, user_id)`。当前角色为 `owner`；邀请、只读成员和多人协作是后续能力。

### auth_sessions

`id`, `user_id`, `workspace_id`, `token_hash`, `device_id`, `device_name`,
`expires_at`, `last_used_at`, `revoked_at`, `created_at`。原始令牌只在登录/注册响应
中返回一次；数据库只保存 SHA-256 哈希。退出登录撤销当前会话，修改密码撤销该用户
全部会话。过期和撤销会话不会参与鉴权。

### admin_sessions

`id`, `user_id`, `token_hash`, `csrf_token_hash`, `expires_at`, `last_used_at`,
`revoked_at`, `created_at`, `user_agent`。管理后台的 HttpOnly Cookie 会话，
与 `auth_sessions` 分开；`Path=/admin`，不能访问业务 `/v1/*`。

### audit_events

`id`, `request_id`, `occurred_at`, `occurred_date`, `user_id`, `workspace_id`,
`session_id`, `client_kind`, `client_version`, `command`, `method`, `route`,
`status_code`, `error_code`, `duration_ms`, `device_id`, `idempotency_key_hash`。
只记录调用元数据，不保存请求体、查询串、任务正文、密码、token、Cookie 或原始 IP。
默认保留 30 天。

### device_auth_requests

`id`, `device_code_hash`, `user_code_hash`, `client_kind`, `device_id`,
`device_name`, `created_at`, `expires_at`, `approved_at`, `approved_user_id`,
`consumed_at`, `last_polled_at`, `poll_interval_seconds`。设备码和用户码使用
HMAC-SHA-256；默认 10 分钟过期，单次消费。

## 7. MySQL 8 参考 DDL

当前 Go 服务启动时由 GORM `AutoMigrate` 建新表，并由
`schema_migrations` 记录版本；已实现迁移包含 `pinned`、外部日历表，以及
`project_folders` / `projects` / `categories` / `kanban_columns` 从单列
`id` 主键到 `(workspace_id, id)` 复合主键的自动重构与数据复制。
完整可执行的 MySQL 迁移文件仍将在后端里程碑维护在 `server/migrations/`。
核心表如下：

```sql
CREATE TABLE workspaces (
  id VARCHAR(64) PRIMARY KEY,
  owner_user_id VARCHAR(64) NULL,
  name VARCHAR(120) NOT NULL,
  revision BIGINT NOT NULL DEFAULT 0,
  created_at DATETIME(3) NOT NULL,
  updated_at DATETIME(3) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE users (
  id VARCHAR(64) PRIMARY KEY,
  email VARCHAR(320) NOT NULL,
  display_name VARCHAR(120) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  status VARCHAR(16) NOT NULL DEFAULT 'active',
  instance_role VARCHAR(16) NOT NULL DEFAULT 'user',
  last_login_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL,
  updated_at DATETIME(3) NOT NULL,
  UNIQUE KEY uk_users_email (email),
  KEY idx_users_status (status),
  KEY idx_users_instance_role (instance_role)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE workspace_members (
  workspace_id VARCHAR(64) NOT NULL,
  user_id VARCHAR(64) NOT NULL,
  role VARCHAR(16) NOT NULL DEFAULT 'owner',
  created_at DATETIME(3) NOT NULL,
  updated_at DATETIME(3) NOT NULL,
  PRIMARY KEY (workspace_id, user_id),
  KEY idx_workspace_members_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE auth_sessions (
  id VARCHAR(64) PRIMARY KEY,
  user_id VARCHAR(64) NOT NULL,
  workspace_id VARCHAR(64) NOT NULL,
  token_hash CHAR(64) NOT NULL,
  device_id VARCHAR(128) NOT NULL DEFAULT '',
  device_name VARCHAR(120) NOT NULL DEFAULT '',
  expires_at DATETIME(3) NOT NULL,
  last_used_at DATETIME(3) NULL,
  revoked_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL,
  UNIQUE KEY uk_auth_sessions_token (token_hash),
  KEY idx_auth_sessions_user (user_id),
  KEY idx_auth_sessions_expiry (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE projects (
  id VARCHAR(64) NOT NULL,
  workspace_id VARCHAR(64) NOT NULL,
  folder_id VARCHAR(64) NULL,
  name VARCHAR(120) NOT NULL,
  color VARCHAR(16) NOT NULL DEFAULT '#4772FA',
  icon VARCHAR(16) NOT NULL DEFAULT '',
  sort_order BIGINT NOT NULL DEFAULT 0,
  archived BOOLEAN NOT NULL DEFAULT FALSE,
  version BIGINT NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL,
  updated_at DATETIME(3) NOT NULL,
  deleted_at DATETIME(3) NULL,
  purged_at DATETIME(3) NULL,
  PRIMARY KEY (workspace_id, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE tasks (
  id VARCHAR(64) PRIMARY KEY,
  workspace_id VARCHAR(64) NOT NULL,
  parent_id VARCHAR(64) NULL,
  project_id VARCHAR(64) NOT NULL,
  category_id VARCHAR(64) NULL,
  kanban_column_id VARCHAR(64) NULL,
  title VARCHAR(500) NOT NULL,
  note MEDIUMTEXT NOT NULL,
  url TEXT NULL,
  priority ENUM('none','low','medium','high') NOT NULL DEFAULT 'none',
  pinned BOOLEAN NOT NULL DEFAULT FALSE,
  status ENUM('open','completed','cancelled') NOT NULL DEFAULT 'open',
  due_date DATE NULL,
  due_time TIME NULL,
  end_date DATE NULL,
  end_time TIME NULL,
  timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Shanghai',
  all_day BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order BIGINT NOT NULL DEFAULT 0,
  completed_at DATETIME(3) NULL,
  version BIGINT NOT NULL DEFAULT 1,
  updated_by VARCHAR(64) NOT NULL,
  created_at DATETIME(3) NOT NULL,
  updated_at DATETIME(3) NOT NULL,
  deleted_at DATETIME(3) NULL,
  KEY idx_tasks_workspace_due (workspace_id, deleted_at, due_date, due_time),
  KEY idx_tasks_project (workspace_id, project_id, deleted_at),
  KEY idx_tasks_parent (workspace_id, parent_id),
  CONSTRAINT fk_tasks_workspace FOREIGN KEY (workspace_id) REFERENCES workspaces(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE checklist_items (
  id VARCHAR(64) PRIMARY KEY,
  task_id VARCHAR(64) NOT NULL,
  title VARCHAR(500) NOT NULL,
  completed BOOLEAN NOT NULL DEFAULT FALSE,
  sort_order BIGINT NOT NULL DEFAULT 0,
  created_at DATETIME(3) NOT NULL,
  updated_at DATETIME(3) NOT NULL,
  KEY idx_checklist_task (task_id, sort_order),
  CONSTRAINT fk_checklist_task FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE reminders (
  id VARCHAR(64) PRIMARY KEY,
  task_id VARCHAR(64) NOT NULL,
  occurrence_date DATE NULL,
  trigger_time TIME NOT NULL,
  timezone VARCHAR(64) NOT NULL,
  note VARCHAR(500) NOT NULL DEFAULT '',
  delivered_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL,
  updated_at DATETIME(3) NOT NULL,
  KEY idx_reminders_task (task_id, occurrence_date),
  CONSTRAINT fk_reminders_task FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE sync_changes (
  revision BIGINT NOT NULL,
  workspace_id VARCHAR(64) NOT NULL,
  entity_type VARCHAR(32) NOT NULL,
  entity_id VARCHAR(64) NOT NULL,
  operation ENUM('upsert','delete') NOT NULL,
  payload_json JSON NOT NULL,
  entity_version BIGINT NOT NULL,
  actor_id VARCHAR(64) NOT NULL,
  device_id VARCHAR(64) NOT NULL,
  created_at DATETIME(3) NOT NULL,
  PRIMARY KEY (workspace_id, revision),
  KEY idx_sync_changes_entity (workspace_id, entity_type, entity_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

## 8. 数据约束与不变量

- `title` 去除首尾空白后不得为空。
- `endDate >= dueDate`；同一天时 `endTime >= dueTime`（若有）。
- `parentId` 不得等于自身，父子链不得成环。
- `projectId=inbox` 始终存在且不可归档/删除。
- 删除项目/文件夹/分类不级联删除任务。
- 重复系列任务和实例 override 属于同一 workspace。
- `deletedAt` 非空实体不可作为父级。
- 所有 JSON 写入需限制大小，防止同步/备份内存放大攻击。

## 9. Android 本机界面偏好

界面偏好属于设备本地状态，不写入任务、不参与服务器/S3 同步，也不得
覆盖其他设备的显示选择。Android 使用 Preferences DataStore
`app_settings` 保存：

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `theme_mode` | enum | `System` | `System/Light/Dark` |
| `theme_palette` | enum | `Qinghui` | 品牌种子色 |
| `text_size` | enum | `Standard` | `Compact/Standard/Large` |
| `dynamic_color` | bool | `false` | Android 12+ 系统动态色 |
| `main_tabs` | CSV enum | 全部页面 | 底栏显示顺序，至少一个 |
| `completed_tasks_mode` | enum | `Collapse` | `Show/Collapse/Hide` |
| `trash_retention_days` | int | `30` | `7/30/90/0`，0 表示永久保留 |

损坏或未知枚举必须回退到默认值，不得导致应用无法启动。`main_tabs` 中的
未知、空白和重复项会被忽略；全部无效时回退到全部页面。

最近删除使用两级软删除：`deleted_at` 非空表示任务已进入回收站，`purged_at`
非空表示用户手动删除或保留时间到期后从回收站页面隐藏。`purged_at` 不清除任务、
检查项或提醒记录，但普通列表和最近删除都不再返回该任务；恢复任务时两个字段同时清空。

## 10. Android 本地迁移方向

以下是早期规划。元数据和 HTTP 待推送记录已被 v21/v22 及[生产写入路径](https://github.com/aaqinghui/qinghui-tasks/blob/main/docs/ARCHITECTURE.md#4-核心写路径)取代。以下表名不可当作当前库结构，也不构成新迁移要求。

- `projects`, `project_folders`, `categories`, `tags`, `kanban_columns`
- `checklist_items`（先从 JSON 双写迁移，再读结构化表）
- `reminders`
- `pending_ops`, `sync_state`, `applied_mutations`

迁移顺序：

1. 建新表并从 `SharedPreferences`/JSON 回填。
2. 启动时校验实体数量和关键字段。
3. 切换读写新表，旧数据保留一个版本用于回滚读取。
4. 备份/S3 协议继续输出兼容 JSON。
5. 至少一个版本稳定后才移除旧存储读取路径。

分类属于工作区元数据。服务端按工作区和分类 ID 记录版本与删除时间。客户在工作区内保留尚未上传的分类和删除标记，按[分类能力协商](API.md#分类同步能力协商)同步。外观与日程主页选择仍属设备偏好。

## 数据链路审计清单

新增或修改字段、表、同步协议、备份或 Agent 工具时，逐层核对并在交付记录留证据：

| 层 | 必查 |
| --- | --- |
| 领域模型 | 字段类型、默认值、空值语义 |
| Android SQLite | 列、迁移、旧值回退、读写测试 |
| Harmony RelationalStore | 列、`addColumn` 可重复升级、旧值回退 |
| HTTP DTO | create/patch 发送、pull 返回、缺失字段兼容 |
| 服务端存储/API | 校验、工作区隔离、revision、tombstone、幂等 |
| 备份/S3 | 导出、导入、合并、旧备份兼容、墓碑 |
| CLI | flag、JSON 输出、退出码、幂等 |
| Agent 工具 | schema、执行器/Store、审批、版本、结果字段 |
| UI | 展示、编辑、排序、空态和同步状态 |

每个字段至少标“已接 / 不适用 / 明确排除”；排除项写理由。没有只存在于一层的字段，才可声明链路完成。
