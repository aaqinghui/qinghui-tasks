# HarmonyOS WorkScheduler 后台同步证据

验收设备：`127.0.0.1:15556`，HarmonyOS API 26 模拟器。

服务：临时 Go 服务 + 临时 SQLite 数据库，仅使用随机合成账号。脚本结束后停止服务，
不保留密码、Token、Authorization 或真实用户数据。

## 调度

- workId：`91001`
- ability：`QinghuiBackgroundSyncAbility`
- 周期：`7200000ms`，即 2 小时
- 网络：`NETWORK_TYPE_ANY`
- `isRepeat=true`，`isPersisted=true`
- 模拟器真实回调进程：`com.qinghui.tasks:workScheduler`

手动触发：

```bash
hdc -t 127.0.0.1:15556 shell \
  "hidumper -s 1904 -a '-t com.qinghui.tasks QinghuiBackgroundSyncAbility'"
```

## 结果

| 检查 | 结果 |
| --- | --- |
| 登录后登记稳定 workId | 通过 |
| 系统真实唤醒独立 `:workScheduler` 进程 | 通过 |
| 进程重启恢复账号与工作 | 通过 |
| 关闭自动同步取消 | 通过 |
| 重新开启登记 | 通过 |
| 退出登录取消 | 通过 |
| 后台 pull + push | 通过，`pulled=1 / pushed=1` |
| 本地 dirty 清理 | 通过，两条任务均为 `dirty=0` |
| 游标推进 | 通过，服务器 revision `1 -> 2`，本地游标 `2` |
| 工作区切换取消并重新登记 | 通过 |
| 401 清除会话并取消 | 通过 |
| 401 保留本地 dirty 任务 | 通过 |
| 通知深链打开任务编辑 | 通过 |
| 分享深链预填快速录入 | 通过 |

后台同步前后：

- 服务器 revision：`1 -> 2`
- 本机任务游标：`2`
- 远端拉取任务：`1`
- 本机推送任务：`1`
- 本地 dirty：`0`

## 自动化

- Gallery：通过
- 共享行为向量：`25/25`
- Hypium：`173`，失败 `0`，错误 `0`
- Debug HAP：构建成功
- 签名 HAP：构建、验签、安装、启动成功

签名 HAP SHA-256：

```text
1fa4f06968a404df6e727d3e268b6ddd5bc132ccf538f2320b0f65b9368386c4
```

## 文件

- `verification.json`：机器可读摘要；
- `hilog-work-scheduler.txt`：注册、取消、真实唤醒、同步结果和 401 日志；
- `auto-sync-on-390.png`：自动同步开启；
- `auto-sync-off-390.png`：自动同步关闭；
- `login-required-after-401-390.png`：401 后回到登录态；
- `notification-deeplink-390.png`：通知深链；
- `share-deeplink-390.png`：分享深链。

## 未验证

- 厂商真机的省电策略、后台配额和长期稳定性；
- WorkScheduler 在真实 2 小时周期上的到点表现；
- 强制让前台慢请求与后台唤醒同时竞争的压力场景。实现使用跨进程文件锁，
  进程内并发由 Hypium 覆盖，但本轮模拟器未人为拖慢服务器制造竞争。
