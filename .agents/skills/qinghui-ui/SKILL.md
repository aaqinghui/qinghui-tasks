---
name: qinghui-ui
description: 清辉清单页面设计、交互缺陷、组件迁移与 UI 审查。按用户动作定位两端入口、宿主和状态归属。
---

# 从一个动作追到返回

先按 docs/EXPERIENCE_CONSISTENCY.md 的共同体验原则写一句话。用户从哪里来，对什么操作，看到哪些信息，成功、失败、取消、返回分别怎样。保留必需信息，列出重复提示。按根 AGENTS.md 控制范围。

- 现有缺陷先按场景查 docs/ui/PAGE_CATALOG.md、docs/UI_BUILD_GUIDE.md 的 bug-fix-workflow 及 design/parity/{presentations,actions}.json 对应项。只取相关片段。跟生产调用到真实宿主、手势、焦点、状态和返回，不能用 Gallery 或同名 Qh 证明一致。
- 公共组件先列全调用点和受影响状态，各入口核对至少一个状态。区分触摸、拖动、键盘焦点、选中、菜单打开。按 docs/AGENT_REFERENCE.md §4 视觉与交互、docs/DESIGN.md 的 ui-copy-and-interaction 及相关条目核对。安全区含透明状态栏、底栏、IME、窄屏与横屏；兼顾深浅色、200% 字号、读屏和减弱动效。
- 新页面、改版或移植再查手册 design/ui-guide.html#p6、design/parity/ANATOMY.md 的对应组合、UI_BUILD_GUIDE 的组件表和 interaction-ownership。移植用 python3 tools/ui_journeys.py <场景名>。新导航按 DESIGN 的 navigation-motion 记录来源、呈现、进入、返回及取消时的焦点和滚动。新页面与组件登记 design/layout-v2.json，检查主题切换、例外与恢复继承。
- 规则分层查 docs/UI_FOUNDATION.md 和 CROSS_PLATFORM_UI.md 相关段落。复用已有变体或页面内组合，缺品牌控件先补两端 Qh，禁止裸颜色、圆角和动效常量。新设计先补共同契约、规则和可看示意图，已有设计注明版本。禁止用固定延时、额外滚动掩盖状态问题。
- 回归覆盖操作中间态、结束、返回和取消。直接拖动至少一次松手前位置断言。组件文档登记两端入口和差异，设计变化同步图解和 PDF，交付记录区分接线、自动测试与设备实测。仅当轮明确要求时做设备验收，用同一 fixture、日期、主题、字号和逻辑视口并排比较，未经比较不得宣称视觉一致。
