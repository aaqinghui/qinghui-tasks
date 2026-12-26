# 安装后体验变更单

基线 b4e54b4，按安装反馈和已确认方案实施。沿用已有工作区，不新建分支。

- 助手创建任务后卡片像透明底，要求所有结果和批量改期、列表一样圆润。assistant_transcript.dart:362 的单任务独用 canvas，改用 assistant_cards.dart:818 的公共卡框。assistant_page_test.dart 验证点击、删除态与引用。
- 管理筛选器删除“开关控制侧栏显示，关闭后可在这里重新打开。”及占位，不补说明。management_page.dart:435，filter_visibility_test.dart 验证可见性仍生效。
- 看板只有一个待办时横滑到末列再返回，任务每次会从上往下滑。project_board.dart:395、626 内外列表没有分别存储位置。project_board_test.dart 检查重建时首列偏移和移列、撤销。明确移到列入口，空列显示待办。重复任务单次移到待办时显式写入空列，避免继承系列列或放弃状态；project_board_test.dart 与 occurrence_state_test.dart 覆盖重复任务、放弃系列移回待办和撤销。
- 普通任务更多属性重复安排、优先级、清单、标签、子步骤与置顶，且不需要上级任务和链接。撤掉 task_editor_advanced_view.dart，保留原值。分类、置顶、移列进入三点菜单（已完成任务也保留置顶），截止日和重复例外进入日期设置。保留快速新增交接、单次和系列的区别。task_editor_relations_test.dart、occurrence_ui_test.dart 等验证保存、取消与不写入。
- 上级任务、清单的下拉与应用风格不一致。14 个位置中随属性页移除两处，对管理与单次编辑的同类选择按列表长度使用选择面板或短菜单。其他低频位置依调研先保留，不全局替换。filter_visibility_test.dart 等验证。
- 侧栏搜任务希望去掉语义模糊的当前范围、全部清单。app_drawer.dart:92 和 task_page.dart:405 改为整页搜索、一个漏斗与可清除的临时条件，返回保留搜索和来源。侧栏整页搜索固定搜全清单，页内搜索保留“仅搜当前视图”开关，搜索头保留排序入口；打开搜索结果后清空的列表筛选会持久化。search_navigation_test.dart 验证返回、取消、持久化、范围与排序，矩阵和日历沿用原语义。

先复现再修复，定向测试后统一运行 scripts/check.sh。设备手感、键盘和读屏另验，无待定产品决策。

评审后补充：design/layout-v2.json 的编辑页 slot 文案由“标签及更多属性”改为“标签”并重新生成；补齐“恢复本次后取消重复面板”“清除调整后放弃任务编辑”不写入的回归测试。design/parity/actions.json、docs/acceptance/*，以及 design/parity/ANATOMY.md、design/ui-guide.html、design/layout-preview-v2.html 中的旧搜索范围示意是迁移与历史设计基线，本批不改写；后续统一刷新验收与设计基线时再同步。
