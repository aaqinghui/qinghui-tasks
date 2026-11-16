# 双端功能与体验进度

状态说明：`DONE` 双端验收通过；`ANDROID` Android 可用、Harmony 未追平；
`DOING` 正在实现；`TODO` 未开始；`BLOCKED` 缺外部条件。

更新时间：2026-11-17。

细化到行为和验收口径的清单见 `docs/parity/FEATURES.md`。

| 领域 | Android | HarmonyOS | 当前差距 / 下一步 |
| --- | --- | --- | --- |
| 应用壳、导航、安全区 | DONE | DOING | Stage 工程、自定义底栏、抽屉和返回栈 |
| Qh 基础组件与 Gallery | DOING | DOING | 先做双端 Gallery，静态截图对齐后再进业务页 |
| 任务核心与本地数据 | DONE | TODO | RelationalStore、今天/收集箱/清单、编辑器 |
| 快速录入与自然语言 | DONE | TODO | 复用解析规则和固定测试向量 |
| 日历六视图 | DONE | TODO | 月历/周/三日/日/年/列表，重复投影 |
| 矩阵 | DONE | TODO | 四象限独立滚动和任务卡 |
| 提醒、通知与桌面卡片 | DONE | TODO | reminderAgentManager / Form Kit |
| 多用户账号与 HTTP 同步 | DONE | TODO | 会话、revision pull/push、冲突 |
| 思源/S3 兼容同步 | DONE | TODO | 鸿蒙首版可后置，先以 HTTP 为主链路 |
| 外部日历 | DONE | TODO | 独立只读日程层，不写入任务表 |
| 跨端体验验收 | DOING | DOING | 截图、同手势录屏、行为断言和金标 |

## 当前里程碑

### M0 环境与契约

- [x] HarmonyOS Command Line Tools 26.0.0、SDK API 26、`hdc` 和模拟器可用。
- [x] 模拟器截图链路 `snapshot_display` 验证通过。
- [x] 鸿蒙工作树迁到纯 ASCII 路径，规避 Hvigor 中文路径拒绝。
- [x] 共享 ADR、组件清单、Gallery 数据和截图协议落库。
- [ ] Android 页面层 Qh 收口清单和静态门禁。

### M1 Qh Gallery

- [ ] Android debug-only Gallery 可启动并截图。
- [ ] Harmony Stage 工程可构建、安装并截图。
- [ ] 基础控件、导航控件、反馈控件和三个业务组件状态对齐。
- [ ] 浅色/深色截图和第一轮差异报告完成。

### M2 应用壳与任务核心

- [ ] 双端自定义底栏、抽屉、顶栏、安全区和返回层级一致。
- [ ] HarmonyOS RelationalStore 任务闭环。
- [ ] 今天、收集箱、清单和任务编辑器的第一条真实用户路径。

## 规则

- Android 追赶期冻结在 1.2.x，只修 bug 和共享契约，不新增大功能。
- 共享契约变更先进入 `main`，`android` 与 `harmony` 再从 `main` 合并。
- 功能只有双端都通过同一组验收才可标记 `DONE`。
- 平台独有能力可以保留，但必须在进度表中单独列出，不能假装已对齐。
