# 鸿蒙 0.2 的组件、导航与安卓对照

> 历史记录：本文保留当时版本与结论。思源同步已移除，主分区和助手页也已扩展；当前行为以 `AGENTS.md`、`docs/EXPERIENCE_CONSISTENCY.md` 和最新交付记录为准。

安卓基准为 `android` 分支 `d05db8d`（1.7.7）。本批鸿蒙版本为 0.2.0（2）。首轮对照按 24 个外观页面、38 个场景查生产入口。菜单、编辑工具和系统返回另追踪到事件的最终处理者。表中的源码检查与后面的模拟器结果分别记录。

## 新功能选哪一层

| 操作 | Android 参考及鸿蒙生产实现 | 调用方负责什么 |
| --- | --- | --- |
| 切换根分区或项目主页 | Android 的 `RetainedPageHost.kt` 和 `TaskFilterNavigation.kt`；鸿蒙 `Index`、`QhNavigation` 和 `TaskDrawer` | 根分区的当前标识同时驱动可见页面、唯一高亮和无障碍选中态。主页使用工作区内的视图 ID，临时打开的历史、管理和设置保留进入来源。 |
| 从来源页进一步编辑或浏览 | `QhChildPageHost.kt`；鸿蒙 `Index` 的 `pageMap` 构建器、`STANDARD` 与 `SLIDE_RIGHT` | 提供路由与回退后的焦点。系统绘制两页之间的交互过渡。`ChildNavigation` 只记本页尚待关闭的浮层，输入法与系统边缘手势由系统接收。[华为导航转场](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-navigation-animation/) |
| 选择清单、优先级或一项命令 | `QhTaskEditorPickers.kt`、`QhAnchoredMenuWindow.kt`；鸿蒙 `QhMenu`、`QhProjectTagsDialog` | 字段菜单传触发器、可用选项与当前值，设置 `anchored`。多选项用 `keepOpen`。标签按当前清单过滤。键盘导航和读屏分别恢复焦点，触摸点击后释放按压反馈。[华为绑定气泡](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-popup-and-menu-components-popup/) |
| 提示说明或编辑联动字段 | `SettingsShellHost.kt` 和 `QuickDateTimeSheet.kt`；鸿蒙 `QhDialog` 的单动作变体、`QuickAddDateTimeSheet` | 说明弹窗只创建一个系统窗口和遮罩。日期、时间、提醒与重复共用草稿，月份网格布局就绪后整块面板进入。确认才把值传回调用方。[华为自定义弹窗](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/arkts-uicontext-custom-dialog/) |
| 直接拖动与月内展开 | `QhCalendarMonthPage.kt` 和 `QhTaskDetailSheet.kt`；鸿蒙 `TaskDrawer`、`QhCalendarMonthGrid`、`QhTaskDetailSheet` | 页面提供所选日期或开关。静止的 `Index.homeWithDrawer` 独占本次开关手势，抽屉、遮罩与任务页共用位移，松手再吸附。可横向滚动的分类条自行消费手势。周行保持相同的身份，按同一展开进度计算位置和任务区高度。 |

首页、收集箱、未来七天、普通清单和看板从 `TaskListView` / `TaskBoardView` 进入。矩阵和搜索核对 `MatrixView`、`QhInlineSearchBar` 和 `TaskSearchPage`。日历核对 `CalendarWorkspace`、标题菜单、月份、列表、年历和日周时间轴。计划、回顾、模板、归档、回收站和清单管理各有独立页面，沿用同一个子页宿主。设置、账号、外观、同步、冲突、外部日历及 Form Kit 的入口与数据归属见[场景索引](../../harmony/COMPONENTS.md)。本批没有把源码覆盖数计为设备通过数。

## 两个额外发现

快速录入预览中的 `#新标签` 原先可以显示，保存时却缺少关联。现在快速录入与详情按当前清单创建或复用标签。切换清单后筛掉属于其他清单的标签，详细设置可接续现有草稿。

S3 原先只能保存表单，思源也缺少对应入口。现在通过「我的 → 同步与备份」测试连接、保存凭据或手动同步。S3 使用 ETag 防止并发覆盖，保留备份内其他平台的扩展字段。思源读写 `reminder.json`、`project.json` 和 `categories.json`，通过逐任务摘要识别双端修改。思源文件接口缺少原子条件写入，回读检查与上传之间仍可能发生并发写入；插件项目文件夹、设置文件和定时后台直连未纳入本版。清辉 HTTP 同步与本地文件恢复继续使用各自的协议。

## 集中验证

- 独立 API 26 模拟器 `qinghui_appearance_v2_390`，视口 390 × 844vp。在日程主页从正文右滑打开侧栏，进入收集箱和已完成归档，从屏幕右边缘返回来源页。分别切换任务与日历后检查底栏选中状态。
- `harmony/scripts/verify-drawer-drag.py` 在手指保持按下时读取任务页的位置。在 1170px 宽的窗口，手指移动 293px，任务页跟随移动 293px。抽屉全开时任务页左边界在 984px，同距离向右收起时停在 691px。抬手后抽屉收起。
- 打开合成任务「提交上季度报销」。清单菜单从触发按钮下缘展开，红旗菜单显示当前优先级，更多菜单、标签多选和新增都从任务详情进入。日期与时间段面板一次呈现月份、时间、提醒和重复。月历点选 12 日后显示对应周的任务区。深色「关于清辉清单」居中显示一张卡片，点「知道了」回到原位。
- 同步使用设备本地转发的模拟服务和合成数据。思源首次从服务端读取 1 项、写入 10 项，再次同步双方更新数均为 0。S3 首次条件写入 11 项，服务端独立核对签名和 `If-None-Match`，第二次同步读取同一对象。真实外部账号和后台调度不在这份设备记录内。
- Hvigor Debug HAP 构建、模拟器签名验证、覆盖安装及启动通过。Hypium 本地用例 252 项通过。外观目录核对 38 个场景、24 个页面、28 类控件和 13 项排布。设备日志与截图归档在未纳入 Git 的 `harmony/build/parity-020/`。真机安装由需求方自行完成。

复验抽屉时，将独立模拟器打开到任务主页，并将 `QH_HDC_TARGET` 指向该实例。在 `harmony/` 下执行 `python3 scripts/verify-drawer-drag.py`。后续修改弹窗、菜单或导航时，按这次改动选择对应入口和操作；手势重点核对拖动中、取消和返回来源三个时刻。
