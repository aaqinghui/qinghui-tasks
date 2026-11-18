# HarmonyOS 后台增量同步

## 1. 定位

后台同步只负责在系统允许时唤醒同一条 HTTP revision 同步链路。它不是精确定时器，
也不是常驻进程，不启动页面，不改变服务器协议、任务 schema、冲突规则或备份/分享/
提醒语义。

API 26 的要求：

- 可重复延迟任务的 `repeatCycleTime` 至少为 2 小时；
- 执行时间由网络、电量、内存和系统策略决定，不保证准时；
- `WorkSchedulerExtensionAbility` 可能运行在独立进程；
- 单次执行窗口有系统上限，应用完成后主动释放当前执行槽。

## 2. 调度参数

| 参数 | 值 |
| --- | --- |
| workId | `91001` |
| ability | `QinghuiBackgroundSyncAbility` |
| repeatCycleTime | `7200000ms`（2 小时） |
| isRepeat | `true` |
| isPersisted | `true` |
| networkType | `NETWORK_TYPE_ANY` |
| purpose | `http_revision_sync_v1` |

手动触发命令：

```bash
hdc -t <target> shell \
  "hidumper -s 1904 -a '-t com.qinghui.tasks QinghuiBackgroundSyncAbility'"
```

命令只用于自动化验收；生产行为仍由系统调度。

## 3. 注册与取消

注册条件同时满足：

1. 已登录清辉服务器；
2. 自动同步开关开启；
3. Asset Store 中仍能读取有效会话令牌。

自动登记场景：

- 登录或注册成功并完成首次同步；
- 应用启动时恢复已有账号和工作；
- 用户重新开启自动同步。

立即取消并清理的场景：

- 用户关闭自动同步；
- 退出登录；
- HTTP 401；
- 切换工作区前清理旧账号；
- 会话或账号不可用。

取消使用 `stopWork(work, true)`。正常完成一次执行使用
`stopWork(work, false)` 释放执行槽，但不删除周期任务。应用重启时先读取持久化配置，
通过 `getWorkStatus` 识别已登记工作，避免重复登记。

## 4. 同步互斥和失败语义

前后台共同调用 `SyncEngine.shared().syncNow(false)`：

- 进程内由 `SyncRunCoordinator` 合并并发请求；
- 跨进程使用应用沙箱 `filesDir/qinghui_http_sync.lock` 排他文件锁；
- 未取得锁的一方直接跳过，不排队、不构造第二套 HTTP 客户端；
- mutationId 继续由任务 ID、本地版本、更新时间和服务器版本确定，超时重试仍幂等。

每次唤醒只执行一次同步，不立即循环重试：

- 网络失败：dirty 和 outbox 保留，等待系统下一周期；
- 协议或服务器失败：本机数据保留，等待下一周期或用户手动同步；
- 409：冲突快照留在本机，不静默覆盖；
- 401：清除 Asset Store 会话，标记登录失效，并取消后续 work；
- 无会话或自动同步关闭：直接结束，不访问网络。

## 5. 验收

纯逻辑测试覆盖：

- 稳定 workId、周期下限和联网条件；
- 注册/取消决策；
- 无会话退出；
- 401 取消；
- 单次失败不立即重试；
- 进程内串行合并；
- `markTaskSynced` SQL 占位符与绑定参数一致。

设备脚本：

```bash
cd harmony
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-work-scheduler.py
```

脚本使用临时 Go 服务和合成账号，验证注册、重启恢复、开关/退出取消、账号切换、
真实 WorkScheduler 唤醒、pull/push、dirty 清理、游标推进和 401 本地数据保留。
证据写入 `docs/harmony/evidence/work-scheduler/`。

## 6. 已知限制

- 模拟器验证了独立 `:workScheduler` 进程和真实系统唤醒，但厂商真机的后台策略、
  省电模式和长期配额仍需真机验收；
- 2 小时是最早重复下限，不是 SLA；后台同步不能替代前台手动同步；
- 当前自动同步开关不提供 Wi-Fi-only 等细粒度网络策略；
- 如果设备长期无法满足网络/资源条件，系统可能推迟执行。
