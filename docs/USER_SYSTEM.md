# 清辉清单用户系统

本文说明 1.0.0 的账号、会话和工作区隔离设计。实现同时覆盖 Go 服务端、
Android 客户端和 `qinghui` CLI。

## 1. 目标与边界

- 用户可以注册、登录、退出，并在 Android 和 CLI 上使用同一个账号。
- 不同账号只能看到自己的任务、清单、分类、文件夹、筛选器、看板和外部日历。
- 本机继续保留 SQLite 离线能力；服务器恢复后按 revision 增量同步。
- 当前只支持个人工作区。`workspace_members` 已为后续邀请、共享清单和多工作区预留，
  但 1.0.0 没有邀请、成员管理或工作区切换 UI。
- 当前没有邮箱验证、找回密码、双因素认证和设备会话列表。修改密码后所有旧会话失效，
  用户需要重新登录。

## 2. 身份模型

```text
user 1 ── n auth_session
  │
  └─ n workspace_member n ── 1 workspace
                                  └─ 任务 / 清单 / 分类 / 文件夹 / 筛选器 / 看板 / 外部日历
```

### users

| 字段 | 说明 |
| --- | --- |
| `id` | `user_` + 随机串 |
| `email` | 统一小写，唯一索引 |
| `display_name` | 显示名称，注册时可选 |
| `password_hash` | bcrypt cost 12 |
| `status` | 当前为 `active` |
| `instance_role` | `user` 或 `admin`，实例级角色 |
| `last_login_at` | 最近登录时间 |

### workspace_members

主键为 `(workspace_id, user_id)`。注册时自动写入 `owner` 角色。后续共享工作区可以复用
这张表增加成员，不需要改任务表。

### auth_sessions

| 字段 | 说明 |
| --- | --- |
| `token_hash` | 32 字节随机令牌的 SHA-256，十六进制保存 |
| `user_id` / `workspace_id` | 会话绑定的用户和工作区 |
| `device_id` / `device_name` | Android 安装 ID 或 CLI 设备名 |
| `expires_at` | 默认登录后 30 天 |
| `last_used_at` | 最多每 5 分钟更新一次，避免每个请求都写库 |
| `revoked_at` | 退出登录或修改密码后写入 |

原始令牌只在注册/登录响应中返回一次，服务端和客户端都不把它写入日志。

### admin_sessions

管理后台使用独立的 HttpOnly Cookie 会话，不保存原始 token，只保存 token 和 CSRF
校验值的 SHA-256 哈希。普通业务 Bearer 会话不能访问管理 API，管理 Cookie 也不能
访问 `/v1/*`。首个注册用户自动成为实例管理员；已有实例启动时如果没有管理员，
优先提升默认工作区 owner，否则提升最早用户。

### audit_events

CLI、App 和管理 API 的调用元数据按请求写入审计表，包括 request ID、命令、设备、
HTTP 状态、错误码和耗时，不保存任务正文、请求体、查询串、密码或 token。默认保留
30 天。

### device_auth_requests

CLI 设备登录使用一次性设备码和用户确认码；用户成功登录即批准设备，CLI 轮询后获得
普通会话 token 并写入本地配置。设备码默认 10 分钟过期且只能消费一次。

## 3. 工作区隔离

首个注册用户接管服务器已有的 `ws_default`，因此升级前的单用户数据可以直接归首个账号。
后续注册用户各自得到新的 `ws_...` 工作区和默认清单/分类。

- `projects`、`categories`、`project_folders`、`kanban_columns` 使用
  `(workspace_id, id)` 复合主键，允许每个工作区都有 `inbox`、`work`、`study`、`life`。
- 任务、标签、筛选器和同步日志使用全局唯一 ID，但所有查询、更新、删除都必须带
  `workspace_id`。
- 跨工作区访问按不存在处理，返回 404，避免泄露资源是否存在。
- 外部日历订阅和事件按工作区保存；后台刷新会遍历所有启用了订阅的工作区。

## 4. 注册策略

`QINGHUI_ALLOW_REGISTRATION` 控制已有用户后的自助注册：

- 数据库中还没有用户时，首个用户始终允许注册，并接管默认工作区。
- 已有用户且配置为 `false` 时，注册返回 403 `REGISTRATION_CLOSED`。
- 已有用户且配置为 `true` 时，新用户注册后自动创建独立工作区。

生产环境建议完成首个账号初始化后关闭自助注册，或在反向代理层增加 IP 限流和邀请控制。

## 5. 登录与会话安全

- 登录失败按“邮箱 + 来源 IP”限流：5 分钟内最多 8 次，超过返回 429 `RATE_LIMITED`。
- 登录与注册都要求密码 8–72 字节；bcrypt 不会接受超过 72 字节的密码。
- 会话默认 30 天，可通过 `QINGHUI_SESSION_DAYS` 调整。
- 退出登录只撤销当前会话；修改密码撤销该用户全部会话。
- 服务端必须部署在 HTTPS 反向代理后；反向代理日志不得记录 `Authorization`。
- `QINGHUI_SECRET_KEY` 仍用于外部日历凭据加密，不能与会话令牌混用。

## 6. Android 行为

设置页「清辉服务器」提供：

- 登录/注册切换，服务器地址、邮箱、密码和注册时的显示名称；
- 已登录账号卡片：显示名称、邮箱、工作区名称；
- 切换账号、退出登录和自动同步开关。

切换账号或退出前会先同步当前账号；同步失败时拒绝切换，避免本地修改丢失。
确认切换后清空本机任务 SQLite、外部日历缓存、分类、清单、文件夹、看板、筛选器和
界面状态，并取消旧账号的本地通知。服务端返回 401 时会清除本机会话，随后清理旧账号数据。

### 首次绑定已有账号

设备尚未绑定任何清辉账号、本机已有任务时，登录已有账号必须先让用户选择本机任务的处理方式：

- `合并到账号`：保留本机任务，拉取账号数据后把本机未同步任务推送上去；同一 ID 的双方修改进入冲突队列，不静默覆盖。
- `仅使用云端`：清除本机任务、分类、筛选器和日程缓存，以账号已有数据为准。
- 弹窗只显示标题和两个直接动作，不放解释小字，也不使用“先单选、再确认”。返回或点空白处只取消本次登录，本机任务不变。注册新账号时新账号没有既有云端数据，不显示该选择。

从已登录账号直接切换到另一个账号时仍先同步旧账号，成功且无冲突后才清理本机旧账号数据。

## 7. CLI 行为

```bash
qinghui auth login begin --server https://tasks.example.com --json
qinghui auth login finish --json
qinghui auth status --json
qinghui auth whoami --json
qinghui auth logout --json
```

会话写入 `~/.config/qinghui/config.json`，权限尝试设为 `600`。自动化环境可以使用
`QINGHUI_API_URL` 和 `QINGHUI_SESSION_TOKEN`。设备登录后 token 自动保存，服务器上
通常只需要配置 `QINGHUI_API_URL`。CLI 不再依赖 Python。

管理员在 `https://<host>/admin` 查看注册、用户、CLI 调用、成功率和耗时；第一版为
只读监控，普通用户不能访问管理 API。

## 8. 升级注意

1.0.0 引入用户、成员、会话表和四个元数据表的复合主键。新部署直接由 GORM 创建完整结构；
从 0.11.x 升级时仍请先备份数据库。服务启动时如果检测到 `project_folders`、`projects`、
`categories` 或 `kanban_columns` 仍是单列 `id` 主键，会在 `schema_migrations` 记录前自动
重命名旧表、创建复合主键表、复制同名列并删除临时表；迁移失败会尝试恢复旧表。首个账号仍可
接管默认工作区。MySQL/SQLite 都使用同一套逻辑，建议先在数据库副本上演练一次。

## 9. 后续演进

- 邮箱验证、找回密码、2FA；
- 设备会话列表和远程撤销；
- 工作区邀请、角色权限和共享清单；
- 可选的注册邀请码或管理员审批；
- 代理感知的真实客户端 IP 配置和分布式限流。
