# HarmonyOS M7 任务视图与元数据证据

## Fixture

- 日期：2026-11-17；
- 物理视口：1170×2532；
- 逻辑视口：390×844vp，density 480；
- 数据：`scripts/seed-tasks-meta-fixture.py` 的 9 个合成任务；
- 不含真实用户数据。

## 截图

| 文件 | 覆盖 |
| --- | --- |
| `future-light` | 未来 6 个日期组、跨日和重复任务 |
| `future-dark` | 深色主题 |
| `future-font200` | 200% 系统字体 |
| `completed-collapse-light` | 已完成折叠 |
| `completed-expanded-light` | 已完成展开 |
| `settings-completed-light` | 设置中的唯一已完成策略入口 |
| `archive-light` | 独立归档页 |
| `management-lists-light` | 清单管理 |
| `management-categories-light` | 分类颜色、emoji 和引用计数 |
| `management-tags-light` | 标签按清单分组 |

每个截图都有 `-390.png` 归一化版本。

## 结果与限制

- 未来视图、滚动恢复、已完成策略、归档和三类管理核心路径已在
  `127.0.0.1:15556` 手工走查；数据库确认标签删除会清理任务引用并更新
  `version`/`dirty`。
- `verify-tasks-meta.py` 是部分自动化：未来视图、滚动恢复等阶段已通过，
  但完整脚本未在时间盒内稳定收口，因此不作为全量设备通过证据。
- 全新安装和 v1→v2 数据库升级结果见 `database-lifecycle.json`。
- 代理提醒仍受模拟器控制名单限制，通知实际触发、动作和取消均未验证；
  不得把本目录截图视为提醒通过。
