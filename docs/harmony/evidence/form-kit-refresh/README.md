# HarmonyOS M12 Form Kit 刷新与重启证据

验收日期：2026-11-18。设备：`127.0.0.1:15556`，API 26 模拟器，
1170×2532 原始截图，390×844 归一化截图。

卡片：

| 尺寸 | FormId | 平台记录 |
| --- | --- | --- |
| 2×2 | `2054764091` | `updateDuration=1800000ms`，`RENDERED` |
| 4×4 | `617449440` | `updateDuration=1800000ms`，`RENDERED` |

平台记录见 `form-manager-init.txt`，卡片配置见 `form-config.json`。两张卡片都
持久化在桌面，重启前后的 FormId 未变化。

## 通过项

CRUD 回放均通过真实应用操作触发，数据库计数和 2×2/4×4 卡片内容同时核对：

| 时间 | 操作 | 数据库（未删除/待办有日期） | 卡片计数 |
| --- | --- | --- | --- |
| 16:56 | 基线 | 10 / 7 | 8 → 8 |
| 17:00 | 新建“卡片验收-新建” | 11 / 8 | 8 → 9 |
| 17:02 | 软删除该任务 | 10 / 7 | 9 → 8 |
| 17:06 | 完成“卡片验收-完成” | 11 / 7 | 9 → 8 |
| 17:09 | 将“发布评审”改到 11 月 19 日 | 11 / 7 | 8 → 7 |
| 17:15 | 跳过 11 月 18 日重复实例 | 11 / 7 | 7 → 6 |

对应截图位于 `crud-*-2x2-390.png` 和 `crud-*-4x4-390.png`；完整 UI 树保存在
同名前缀的 `-layout.json`。

设备重启：

- 17:15:22 发起重启，25 秒后 HDC 重新连接；
- 17:18:06 桌面恢复 2×2 与 4×4 卡片，计数均为 6；
- FormId `2054764091` / `617449440` 保持不变。

证据：`after-reboot-2x2-390.png`、`after-reboot-4x4-390.png`、
`after-reboot-form-manager.txt`。

账号 A：

- 服务器账号 A 的卡片显示合成任务，2×2 和 4×4 计数一致；
- 证据：`account-a-2x2-390.png`、`account-a-4x4-390.png`。

深链接：

- 卡片标题/空白区打开“今天”；
- 任务行打开对应编辑器和重复实例日期；
- 添加按钮打开快速录入。

证据：`deeplink-*.png` 和 `deeplink-*-layout.json`。

视觉状态：

| 场景 | 证据 |
| --- | --- |
| 今天，浅色 | `visual-today-light-2x2-390.png`、`visual-today-light-4x4-390.png` |
| 今天，深色 | `visual-today-dark-2x2-390.png`、`visual-today-dark-4x4-390.png` |
| 接下来，浅色 | `visual-upcoming-light-2x2-390.png`、`visual-upcoming-light-4x4-390.png` |
| 空态，浅色 | `visual-empty-light-2x2-390.png`、`visual-empty-light-4x4-390.png` |
| 系统最大字号（平台上报 1.45 倍） | `visual-font200-light-2x2-390.png`、`visual-font200-light-4x4-390.png` |

截图同时保留 1170×2532 PNG 和 390×844 PNG，布局树在同名 `-layout.json`。

## 未验证项

1. **30 分钟平台定时刷新未验证。** `form_config` 为 `updateDuration=1`，
   FormMgr 记录为 `1800000ms`，但这只能证明调度注册，不能证明至少一次平台
   `onUpdateForm`。本轮未完成完整等待，不写成通过。
2. **账号 B/双账号切换未验证。** 切换确认框出现并提交后，页面回到登录表单，
   未得到稳定的 B 账号卡片；按要求停止重试。账号 A 的单账号卡片证据有效，
   但不能外推为双账号隔离通过。
3. **真机未验证。** 所有设备结果来自 API 26 模拟器。
4. 任务编辑器的日期 pill 在日期弹窗选完后未立即重绘；保存后数据库日期和卡片
   日期均正确。该既有 UI 行为不在本次 Form Kit 修复范围内。

## 构建与测试

- Gallery 静态检查：30 条固定文案、32 个 token 颜色、46 个共享 SVG、
  `QhGlyph` 页面调用 0；设备 GalleryAbility 已启动并截图
  `gallery-device*.png`。
- 行为向量：25/25 通过，负样例均被拒绝，见 `behavior-vectors.txt`。
- Hypium：175/175 通过，0 failure，0 error，见 `hypium-test-results.txt`。
- 签名 HAP SHA-256：
  `8ed055e37a5b3e6027187b346807a0d0da1436e2e8da10cb82294277cb53bb0e`。
- 构建、安装和启动日志：`build.log`，最终 `install -r` 与
  `aa start -a EntryAbility -b com.qinghui.tasks` 成功。
- 应用 hilog 摘要：`hilog-form-refresh.txt`。

## 复现

```bash
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export QH_HDC_TARGET=127.0.0.1:15556
export PATH="$HOME/install/command-line-tools/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"

cd harmony
python3 scripts/seed-form-fixture.py today --base-date 2026-11-18
python3 scripts/capture-form-kit-refresh-evidence.py capture crud-before
./scripts/verify-behavior-vectors.sh
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
QH_HDC_TARGET=127.0.0.1:15556 ./scripts/build-sign-install.sh
```

`capture-form-kit-refresh-evidence.py` 会把当前 2×2/4×4 卡片、FormMgr 记录、
数据库计数、截图和布局树写回 `verification.json`；它不会修改任务 schema 或
同步协议。
