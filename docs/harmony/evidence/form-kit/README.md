# HarmonyOS Form Kit 证据

日期：2026-11-17。设备：`127.0.0.1:5555`，API 26 模拟器。

截图使用独立合成数据，覆盖逾期、今天、重复实例、超长标题、未来七天、空态和
200% 字体。`verification.json` 记录 Form ID、尺寸、刷新结果、深链结果、构建、
Hypium、截图 SHA-256 和未验证项。

| 文件 | 状态 |
| --- | --- |
| `today-2x2-light.png` | 2×2，逾期与今天，浅色 |
| `today-4x4-light.png` | 4×4，八项任务，浅色 |
| `today-2x2-dark.png` | 2×2，逾期与今天，深色 |
| `today-4x4-dark.png` | 4×4，八项任务，深色 |
| `today-2x2-font200-light.png` | 2×2，系统大字，保留标题、计数和一条完整任务 |
| `upcoming-2x2-light.png` | 今天为空，回退到“接下来” |
| `empty-2x2-light.png` | 完全空态 |

未验证项以 `verification.json` 的 `unverified` 为准，不能把本目录理解为真机
后台刷新、账号切换或系统重启验收已完成。
