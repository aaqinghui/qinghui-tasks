# HarmonyOS M10 外部日历设备验收

验收日期：2026-11-17

设备：`emulator-5556`，物理 `1170 × 2532`，逻辑视口 `390 × 844`。

数据：隔离 SQLite 临时服务器、随机合成账号、本地合成 ICS；不使用真实账号、
真实日历或生产服务器。`verification.json` 记录逐项结果和截图 SHA-256。

## 结果

全部 14 项检查通过：

- 隔离服务器与合成 ICS；
- 登录、订阅新增与刷新；
- 不可达 URL 的中文错误与旧缓存保留；
- 月/日/三日/周/列表和只读详情；
- Today 与矩阵计数保持 0；
- 订阅编辑、删除和缓存一致性；
- 独立任务/外部日历数据库；
- 停服重启后的缓存恢复；
- 浅色/深色；
- 退出登录清理外部缓存。

数据库核对：

| 时点 | 订阅 | 事件 | 窗口 |
| --- | ---: | ---: | ---: |
| 退出前 | 1 | 5 | 1 |
| 退出后 | 0 | 0 | 0 |

外部日历库只有 `external_subscriptions`、`external_events`、
`external_cache_windows` 和 `external_cache_meta`；任务库没有外部日历表。
退出后任务行数仍为 0，证明只读事件没有混入任务表。

## 截图

- `external-list-light-390.png`：订阅名称、类型、日历数、状态和操作；
- `external-error-light-390.png`：不可达 URL 的可操作中文错误；
- `external-detail-light-390.png`：只读详情，无完成/编辑/矩阵入口；
- `calendar-month-light-390.png`：月视图来源色与只读标识；
- `calendar-day-light-390.png`：日视图定时事件；
- `calendar-three-day-light-390.png`：三日视图；
- `calendar-week-light-390.png`：周视图全天与定时事件；
- `calendar-list-light-390.png`：列表视图；
- `external-list-dark-390.png`、`calendar-month-dark-390.png`：深色主题；
- `calendar-offline-cache-light-390.png`、`external-offline-cache-light-390.png`：
  停服重启后读取缓存；
- `external-after-logout-390.png`：退出后不再展示旧账号订阅。

原始 `1170 × 2532` PNG 与 `390 × 844` 归一化 PNG 同目录保存。

## 复现

```bash
cd harmony
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-external-calendar.py
```

脚本只有在全部步骤成功时才写 `status=pass`；任何超时或断言失败都会写
`status=fail` 并以非零退出码结束。
