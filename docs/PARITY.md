# 双端功能与体验进度

状态说明：`DONE` 双端验收通过；`ANDROID` Android 可用、Harmony 未追平；
`DOING` 正在实现；`TODO` 未开始；`BLOCKED` 缺外部条件。

更新时间：2026-11-17。

细化到行为和验收口径的清单见 `docs/parity/FEATURES.md`。
并排审计行动项见 `docs/parity/ACTION_ITEMS.md`。

| 领域 | Android | HarmonyOS | 当前差距 / 下一步 |
| --- | --- | --- | --- |
| 应用壳、导航、安全区 | DONE | DONE | 自定义底栏、抽屉、顶栏、返回栈和设置入口 |
| Qh 基础组件与 Gallery | DONE | DONE | 双端 Gallery 已构建、安装、截图并通过结构复核 |
| 任务核心与本地数据 | DONE | DONE | RelationalStore、今天/收集箱/清单、编辑器和快速录入已闭环 |
| 未来视图、已完成与元数据 | DONE | DONE | 未来 7 天、三种已完成策略/归档、清单/分类/标签管理已完成 |
| 快速录入与自然语言 | DONE | DONE | 中文日期/时间、属性、可编辑 chip 和保存字段已闭环 |
| 日历六视图 | DONE | DONE | 列表/日/三日/周/月/年、时间轴、空档创建和状态恢复已完成 |
| 矩阵 | DONE | DONE | 四象限独立滚动、分类筛选和任务卡已完成 |
| 提醒、通知与桌面卡片 | DONE | BLOCKED | Form Kit 2×2/4×4 已完成模拟器验收；代理提醒代码、重排和深链完成，但模拟器 `valid=0`，实际通知动作待获批真机 |
| 多用户账号与 HTTP 同步 | DONE | DONE | Asset Store 会话、revision pull/push、冲突、401 和账号切换；后台定时同步待补 |
| 思源/S3 兼容同步 | DONE | TODO | 鸿蒙首版可后置，先以 HTTP 为主链路 |
| 外部日历 | DONE | DOING | 独立只读日程层、独立数据库和账号清理已完成；合成 ICS 设备通过，CalDAV 真实服务端到端待补 |
| 分享文本与本地备份 | DONE | DONE | 双端系统分享进入快速录入；JSON 备份兼容，只补缺失 ID、不覆盖已有数据 |
| 跨端体验验收 | DOING | DOING | 截图、同手势录屏、行为断言和金标 |

## 当前里程碑

### M0 环境与契约

- [x] HarmonyOS Command Line Tools 26.0.0、SDK API 26、`hdc` 和模拟器可用。
- [x] 模拟器截图链路 `snapshot_display` 验证通过。
- [x] 鸿蒙工作树迁到纯 ASCII 路径，规避 Hvigor 中文路径拒绝。
- [x] 共享 ADR、组件清单、Gallery 数据和截图协议落库。
- [x] Android 页面层 Qh 收口清单和静态门禁。

### M1 Qh Gallery

- [x] Android debug-only Gallery 可启动并截图。
- [x] Harmony Stage 工程可构建、签名、安装并截图。
- [x] 基础控件、导航控件、反馈控件和三个业务组件状态对齐。
- [x] 浅色/深色截图和第一轮差异报告完成。

### M2 应用壳与任务核心

- [x] Android 页面级金标、QhDrawer、QhPageHeader、QhIcon 入口。
- [x] HarmonyOS 自定义底栏、抽屉、顶栏、安全区和返回层级。
- [x] HarmonyOS RelationalStore 任务闭环。
- [x] 今天、收集箱、清单和任务编辑器的第一条真实用户路径。

### M3 日历、矩阵与重复投影

- [x] HarmonyOS 重复规则动态投影。
- [x] HarmonyOS 日历月视图和当天任务展开。
- [x] HarmonyOS 四象限矩阵。

### M4 页面一致性修复

- [x] 快速录入自然语言解析和可编辑 chip。
- [x] 任务编辑器底部 Sheet、完整字段和未保存确认。
- [x] 今天区段卡、页头字号、分类 badge 和编辑器控件语言。
- [x] 共享 SVG 图标替换和空态语义图标。

### M5 日历其余视图

- [x] HarmonyOS 列表、日、三日、周、年视图。
- [x] HarmonyOS 日/三日/周时间轴和空档创建。
- [x] 六视图状态恢复与 390×844 截图。

### M6 行为向量与提醒

- [x] Harmony 输出 25 条共享行为向量并通过同一 comparator。
- [x] Harmony `reminderAgentManager` 多提醒、CLOSE/SNOOZE 动作、重排和深链代码。
- [BLOCKED] 模拟器返回 `1700002` 且 `valid=0`；待进入代理提醒控制名单的设备
  验证通知按时触发、完成/稍后、改期与重复实例清理。

### M7 任务视图与元数据

- [x] Harmony 未来 7 天、已完成策略和独立归档视图。
- [x] 清单、分类、标签的新建、重命名、归档/恢复和安全删除。
- [x] 关键路径设备手工走查、390×844 截图和数据库升级证据；
  全链路 UI 自动脚本未稳定收敛，不能把它标为全量设备自动化通过。

### M8 筛选与搜索

- [x] 任务页清单/分类/标签/优先级/日期/已完成组合筛选。
- [x] 自定义筛选器保存、应用、编辑、删除和重启恢复。
- [x] 搜索遵循当前视图、筛选器和元数据范围。
- [x] 数据库 v3、v1/v2→v3 迁移、390×844 截图和分阶段设备断言；
  整轮 UI 自动脚本仍受 HDC dumpLayout 偶发阻塞，不标为全量自动门禁通过。

### M9 账号与 HTTP 同步

- [x] Harmony 注册/登录/退出与 Asset Store 会话安全存储。
- [x] revision pull、幂等 mutation push、metadata/filters 合并。
- [x] 409 冲突保留与处理、401 会话失效、账号切换前同步。
- [x] schema v4、真实临时服务器设备验收和 v1/v2/v3→v4 迁移。

### M10 外部日历

- [x] 外部 ICS/WebCal/CalDAV 只读订阅、独立日程缓存和账号清理。
- [x] 合成 ICS 设备端到端、五种日历视图、错误缓存和退出清理。
- [ ] 真实 CalDAV 服务端设备验收。
- [x] Form Kit 今日任务卡片，2×2/4×4、深色、空态、接下来、200% 字体和深链。
- [ ] WorkSchedulerExtensionAbility 后台同步。

### M11 分享与备份

- [x] 官方 `ShareExtensionAbility` 接收纯文本、链接和 HTML 分享，分享面板可见。
- [x] 分享后打开快速录入并预填，不自动建任务；普通启动和通知深链不互相覆盖。
- [x] JSON 导出/合并恢复，重复导入只跳过已有 ID，保留 dirty/outbox 语义。
- [x] Hypium 139/139、行为向量 25/25、HAP 构建签名安装和设备走查通过。
- [ ] 第三方应用的富 HTML 分享抽样。
- [ ] 备份页深色截图和系统选择器取消点击补录。

### M12 Form Kit

- [x] 今日卡片投影、卡片进程数据刷新和任务变化编排。
- [x] 2×2/4×4 布局、浅色/深色/空态/接下来/200% 字体和桌面渲染。
- [x] 标题、任务、添加按钮深链和新建/完成任务后的计数刷新。
- [x] Hypium 156/156、Gallery、行为向量 25/25、Debug HAP 构建通过。
- [ ] 30 分钟平台定时刷新、删除/改期设备回放和重启恢复。
- [ ] 真机卡片验收。

## 规则

- Android 追赶期冻结在 1.2.x，只修 bug 和共享契约，不新增大功能。
- 共享契约变更先进入 `main`，`android` 与 `harmony` 再从 `main` 合并。
- 功能只有双端都通过同一组验收才可标记 `DONE`。
- 平台独有能力可以保留，但必须在进度表中单独列出，不能假装已对齐。
