# Android 外部日历真实链路验收

日期：2026-11-17
设备：`emulator-5556`
逻辑视口：390×844
版本：`1.2.0 (20)`，Debug 包

## 1. 目标

本验收补齐 Android 外部日历此前只覆盖“不可达服务器错误路径”的缺口，使用仓库内
Go 服务和真实 HTTP 请求完成：

1. 合成账号登录清辉服务器；
2. 在 Android UI 新增 ICS 订阅并刷新；
3. 验证每日重复、单次改期例外、全天事件、地点和说明；
4. 验证只读详情、任务/矩阵隔离和独立缓存；
5. 验证不可达地址的中文错误与旧缓存保留；
6. 验证删除清理和重启恢复。

本验收不修改 API、数据库 schema、备份 JSON、同步协议、版本号或正式签名配置。

## 2. 可重复脚本

```bash
tools/verify-android-external-calendar.sh
```

已有 Debug APK 时可跳过 Gradle 构建：

```bash
tools/verify-android-external-calendar.sh --skip-build
```

脚本执行以下隔离步骤：

- 用 `mktemp` 创建一次性目录，数据库、账号、密码、Token、服务日志、UI XML
  和中间截图均不进入仓库；
- `tools/external-calendar-e2e-server/` 直接加载仓库内 `server/internal/httpapi`
  与临时 SQLite，在随机回环端口启动，不读取 `server/.env`；
- Python 本地 HTTP 服务提供动态合成 ICS，日历名固定为“合成日历源”；
- 脚本生成随机 `@example.invalid` 账号和随机密码；
- 安装 Debug APK、清理应用数据，并把设备临时设为 1170×2532 / 480dpi；
- 全程只操作 `emulator-5556`，退出时恢复原显示参数并删除临时服务、数据库和
  中间产物。

脚本成功或失败都会删除临时服务和本地中间目录；失败时使用
`verification.json` 的 `failedStep` 定位，不把凭据、Token、原始服务日志或
临时数据库复制到仓库。

## 3. 合成日程

ICS 以设备当天为基准动态生成：

| 场景 | 数据 |
| --- | --- |
| 每日重复 | 今天 09:00–09:30，`FREQ=DAILY;COUNT=10` |
| 单次改期例外 | 明天原 09:00 实例改到 14:00–14:30 |
| 全天事件 | 后天 00:00 至次日 00:00 |
| 地点/说明 | 会议室 A/B、线上合成会议室和固定验收说明 |

日历属性包含 `X-WR-CALNAME:合成日历源`，因此列表、详情和截图只显示合成来源名，
不会显示回环端口或真实日历地址。

## 4. 覆盖场景

脚本按顺序断言：

1. 设置 → 同步与备份 → 清辉服务器：真实 Go 服务登录成功；
2. 设置 → 外部日历订阅：新增 ICS 后显示子日历和“只读”；
3. 立即刷新：服务端 `lastSyncedAt` 前进且状态为 `ok`；
4. 日历：当前月显示上午、下午和全天日程；
5. 详情：显示“外部日历 · 只读”、时间、地点、说明和来源；
6. 只读边界：详情无完成、编辑、删除任务或矩阵入口；
7. 领域隔离：今天页保持 `0 项待完成`，矩阵不出现外部日程，两端任务表均为 0；
8. 错误路径：服务端订阅 URL 改为不可达地址后刷新，显示中文可操作错误；
9. 缓存保留：错误前后客户端外部事件行数一致，日历仍可看到旧日程；
10. 删除：服务端订阅、客户端订阅和客户端事件缓存均归零，日历不再显示日程；
11. 重启：重新添加有效订阅并重启应用后，外部事件缓存和日历恢复。

## 5. 证据

目录：`docs/android/evidence/external-calendar/`

| 文件 | 内容 |
| --- | --- |
| `01-subscription-list.png` | 新增成功后的订阅列表 |
| `02-add-subscription.png` | 新增 ICS 弹窗 |
| `03-refresh-success.png` | 成功刷新后的订阅列表 |
| `04-calendar-readonly.png` | 当前月和当天只读日程 |
| `05-event-detail.png` | 只读详情 |
| `06-error-retains-cache.png` | 中文错误卡片与 Toast |
| `07-error-cache-calendar.png` | 错误后旧缓存仍在日历显示 |
| `08-subscription-deleted.png` | 删除后的空列表 |
| `09-restart-recovered.png` | 重启后的缓存恢复 |
| `verification.json` | 场景结果、计数、截图 SHA-256 和脱敏声明 |

![订阅列表](evidence/external-calendar/01-subscription-list.png)

![新增订阅](evidence/external-calendar/02-add-subscription.png)

![日历只读展示](evidence/external-calendar/04-calendar-readonly.png)

![只读详情](evidence/external-calendar/05-event-detail.png)

![错误保留缓存](evidence/external-calendar/06-error-retains-cache.png)

![删除订阅](evidence/external-calendar/08-subscription-deleted.png)

截图原始像素均为 1170×2532，对应 390×844 逻辑视口。

最近一次结果：

- 8/8 场景通过；
- 客户端外部事件 11 条，任务表 0 条；
- 服务端任务表 0 条，外部事件存储 3 条；
- 错误前后客户端外部事件缓存均为 11 条；
- 重启后外部事件缓存仍大于 0，任务表仍为 0。

## 6. 客户端修复

真实链路暴露了一个刷新错误路径缺陷：

- 原实现收到服务端刷新失败后直接结束，没有重新拉取订阅状态，错误卡片仍停留在
  `ok`；
- 原始服务端异常多为英文网络错误，不适合作直接用户提示。

最小修复：

- 刷新失败后仍执行一次订阅/事件同步，以更新服务端记录的错误状态；事件同步失败
  不会清空已有缓存；
- 订阅卡片和 Toast 使用中文可操作提示，不展示上游英文异常或可能的地址细节；
- 登录失效仍单独提示重新登录；
- 新增 JVM 测试覆盖中文提示和上游细节隐藏。

未修改外部日历 API、客户端 DTO、SQLite 表、备份 JSON、任务统计和只读视觉结构。

## 7. 已知限制

- 本验收使用真实 Go handler、临时 SQLite、真实 Android HTTP 和 UI，但不启动
  `server/cmd/qinghui` 独立进程，因此不覆盖 `.env` 加载、监听端口固定值和进程
  信号关闭；
- CalDAV 共用同一 Android DTO 和页面，但本脚本只覆盖真实 ICS/WebCal 链路；
- 模拟器使用回环服务，不覆盖公网 TLS、反向代理、DNS 或证书错误；
- 脚本驱动 UIAutomator 文本和内容描述，若核心导航文案变化需要同步更新断言；
- 失败时不会生成“通过”报告；报告中的失败步骤用于定位，不替代手工排查。
