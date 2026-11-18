# HarmonyOS CalDAV 外部日历验收

日期：2026-11-18
设备：`127.0.0.1:15556`（`qinghui_parity_390`）
视口：1170×2532 物理像素 / 390×844 逻辑像素
数据：随机临时账号、随机端口、临时 SQLite，结束后清理

## 1. 结论

本轮使用仓库内本地 CalDAV 夹具和临时清辉服务器完成真实 HTTP 链路验收，
没有使用真实公网、用户日历或合成 ICS 冒充 CalDAV。

| 运行 | 场景 | 结果 |
| --- | --- | --- |
| 主 UI 运行 | 夹具协议、订阅、子日历、六种只读视图、统计隔离、刷新、认证/URL 失败、删除、重启、401 | 37/37 |
| 账号清理续跑 | 401 后重登、切换账号、退出登录缓存清理 | 5/5 |
| 夹具自测 | principal、calendar-home、PROPFIND、calendar-query、multiget、GET、ETag、ctag、Basic Auth | 9/9 |

主 UI 运行在第 37 个场景后，测试脚本替换预填邮箱时使用了错误的文本清空方式，
导致后续重登步骤超时；这不是客户端账号清理回归。使用系统全选替换文本后，
账号清理续跑 5/5 通过。原始主运行报告保留为 `verification-core-ui.json`，
合并报告为 `verification.json`，没有把两次运行伪装成一次。

## 2. 缓存结果

| 阶段 | 订阅 | 事件 | 说明 |
| --- | ---: | ---: | --- |
| 初始订阅 | 1 | 7 | 两个子日历，六个对象展开为七个事件 |
| 刷新新增 | 1 | 8 | 夹具追加一个日程后刷新成功 |
| 认证失败 | 1 | 8 | 旧缓存保留，状态显示同步失败 |
| URL 失败 | 1 | 8 | 旧缓存保留，状态显示同步失败 |
| 重启恢复 | 1 | 8 | 断网重启后仍可读取缓存 |
| 401 | 0 | 0 | 登录失效后外部缓存清空 |
| 删除订阅 | 0 | 0 | 订阅与事件清空；留有一条空窗口标记 |
| 切换账号 | 0 | 0 | 旧账号缓存清空，新账号无旧订阅 |
| 退出登录 | 0 | 0 | 外部缓存和任务表均清空 |

客户端 `qinghui_tasks.db` 与服务器任务表在验收结束时均为 0 行；
外部事件只写入独立的 `qinghui_external_calendar.db`。

## 3. 证据文件

- `01-subscription-created-light-390.png`：CalDAV 订阅创建成功，显示 2 个子日历
- `02-subcalendars-light-390.png`：子日历展开与只读标记
- `03-calendar-month-light-390.png`：月视图只读日程
- `04-event-detail-light-390.png`：只读详情，无任务编辑入口
- `05`–`08`：日、3 日、周、列表视图
- `09-refresh-added-light-390.png`：刷新后新增日程
- `10`/`11`：认证失败、URL 失败时旧缓存仍可见
- `12`/`13`：深色主题订阅页与月历
- `14-subscription-deleted-light-390.png`：删除后的空订阅页
- `15-restart-cache-light-390.png`：服务停止并重启后的缓存恢复
- `16-session-401-cleared-light-390.png`：401 清理后的外部日历页
- `17-account-switch-cleared-light-390.png`：切换账号后的空订阅页
- `18-logout-cleared-light-390.png`：退出登录后的空状态
- `19-cache-refresh-light-390.png`：刷新新增日程后的月历（最终 HAP）
- `verification.json`：合并场景、脱敏请求摘要、缓存计数、任务表 0、截图 SHA-256
- `verification-core-ui.json`：主 UI 原始报告，保留脚本中止状态
- `verification-account-cleanup.json`：账号清理续跑原始报告
- `verification-protocol.json`：本地 CalDAV 夹具自测与脱敏请求统计
- `hilog-external-calendar.txt`：最终 HAP 的外部日历相关 hilog，无 URL、账号或凭据

## 4. 未验证

- 未连接真实第三方 CalDAV 服务（iCloud、Fastmail、飞书等）；
- 未覆盖公网 TLS、反向代理、DNS 和证书错误；
- 夹具不展开 `VTIMEZONE`，使用 IANA `TZID=Asia/Shanghai`；
- CalDAV 写入、邀请回复和提醒投递不在本轮范围；
- 主 UI 运行的汇总缓存字段因脚本中止没有落盘，刷新/失败/重启的精确计数由
  hilog、夹具确定性和逐个场景断言共同证明，已在合并报告中注明。
