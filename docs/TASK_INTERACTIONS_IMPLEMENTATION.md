# 清辉清单交互实施方案

2026-12-27 · [需求与验收](TASK_INTERACTIONS_PRD.md) · 基线 fab03ec8，安装包对应版本未知。分支 feat(ui)/task-interactions，禁止在主检出开发。

## 实施顺序与复现

先在实际页面增加失败断言，再实现并回跑同组。每一项均遵守 UI_INTERACTION_RULES 和生成令牌规则。以下位置按基线标注。

| 批次 | 证据 | 改动与状态 | 先失败的断言 |
| --- | --- | --- | --- |
| 控件 | qh_components.dart 303、428 每个状态各自绘制。qh_theme.dart 335 采用默认开关。qh_filter_menu_components.dart 254 关闭动画，management_page.dart 517 仍为默认时长 | 共享段轨道只绘一个指示器，用相对位置做可打断插值。缩小开关绘制范围，保留 Material 语义。统一锚点和底部菜单，更新 design/tokens.json 与生成物 | control_layout_test、界面回归检查跨段中间位置、拖动、触控和减少动态。筛选器更多菜单核对样式与返回 |
| 筛选 | management_editors.dart 350–453 自动聚焦对话框、四种纯文字选择和 Wrap。task_filter_sheet.dart 240–271 复现同类换行 | 复用 showModalBottomSheet 和现有选择字段，提取共享优先级展示和稳定日期网格。保留名称、ID、includeCompleted 草稿及错误。管理页新建、编辑共用入口 | 从管理打开，检查 BottomSheet、未聚焦、键盘不同高度标题坐标、选中前后边界、保存后再编辑。验证全部和无的差别 |
| 标签 | management_page.dart 602–698 按清单枚举全部行，只有非空组有卡片。management_editors.dart 46–143 无图标选择 | 用清单 ID 记录会话内折叠，按可用宽度限制两行。搜索面板按 projectId 订阅标签和使用数，复用原编辑、删除命令 | 50 个标签、第二个清单与两个空组。测折叠、搜索、编辑、取消、使用数和窄屏 |
| 看板 | task_page.dart 363、526 排除 inbox 且额外占行。task_page_projection.dart 49 不带放弃。project_board.dart 395、652、705 底留 112 且复用普通行 | 解析系统清单 ID，保留独立筛选。标题内响应式入口，横向主体收回底部空白，列内留可滚动尾部。复用移动、重复与撤销逻辑 | project_board_test 与新回归检查系统入口、放弃恢复、标题同排、高度、长按拖动及移列按钮，重复实例撤销 |
| 完成 | task_page_completion.dart 18–115 先写后原位占位，task_page.dart 316–359 重新分组，task_group_section.dart 236 直接替换子树。app_shell.dart 214–284 的加号抬高浮动提示 | 保留事务及稳定 ID，勾选、划线、占位与落位分阶段。用当前可见行几何做局部过渡，按任务与实例跟踪，超出视口或分组不可用提供查看。底部反馈按可用宽度避让，保留原撤销保护。日历、看板和草稿分别接入 | widget_test、task_page_actions_test、search_navigation_test 加中间态、连续完成、隐藏和撤销断言。失败时无假成功，离开视图清理临时状态 |

## 数据核对

业务值不加字段。收集箱沿用稳定 ID inbox，不创建同名清单。瞬时动效、折叠、看板显示模式、标签搜索与展开不跨设备，既有设置沿用原存储策略。未改变字段的空值、时间、删除标记、冲突和版本语义。引用未知列仍保留来源列。

| 业务操作 | SQLite 和入口 | HTTP、S3 与备份 | 往返检查 |
| --- | --- | --- | --- |
| 完成、撤销、收集箱移列 | TaskController → task_repository_task_commands，taskId 及原始 occurrenceDate，status、completedAt、kanbanColumnId 和实例覆盖 | 现有任务发送队列、远端任务映射、S3 任务快照和个人备份；移回待办清空列，完成与放弃互斥 | 另一库接收后更改再回传，备份还原，重复及撤销回归 |
| 标签及筛选器 | OrganizerController → 标签 ID、projectId、颜色、关联、筛选条件和墓碑 | 原组织数据发送队列、S3 元数据与备份，保持标签稳定 ID，普通界面关闭不写入 | 核对标签使用、筛选范围及删除后失效关联，项目已有同步和备份测试联跑 |
| 显示反馈 | Widget、控制器以及页面本次会话 | 无新增持久化变化，无需新增协议或迁移 | 切换页面、重启、取消和减少动画 |

## 检查与交接

定向用例先红后绿。核对设计与交互生成物，保留全部行为向量和交互样例。执行 dart analyze lib、./scripts/check.sh、鸿蒙 CPF 检查、git diff --check。按数据、交互和范围分别复查最终差异，记录自动证据及待验项至 MIGRATION_STATUS。无未决产品选择，设备验收按 PRD 单列。仅提交本地功能分支。
