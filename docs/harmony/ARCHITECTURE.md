# 清辉清单 HarmonyOS Stage 架构

## 1. 当前范围

`harmony/` 是 HarmonyOS NEXT 的 Stage 模型工程，使用 ArkTS、ArkUI 和状态管理 V2。
当前里程碑只交付可构建、可签名、可安装的工程骨架和 `Qh Gallery` 组件验收页，
不包含任务数据库、账号、网络同步、提醒或 Form Kit。

工程使用 API 26、Stage 模型和单入口 `EntryAbility`。HAP 的包名是
`com.qinghui.tasks`，页面入口是 `entry/src/main/ets/pages/Index.ets`。

## 2. 目录

| 路径 | 职责 |
| --- | --- |
| `entry/src/main/ets/entryability/` | Stage `UIAbility` 生命周期和页面装载 |
| `entry/src/main/ets/pages/` | Gallery 页面、弹层编排和主题切换 |
| `entry/src/main/ets/components/` | 可复用 `Qh*` ArkUI 组件 |
| `entry/src/main/ets/theme/` | `design/tokens.json` 的鸿蒙语义映射 |
| `entry/src/main/ets/data/` | Gallery 固定测试数据 |
| `entry/src/main/resources/` | 模块资源、图标和页面清单 |
| `scripts/` | 固定文案/Token 静态检查和本地构建签名脚本 |
| `docs/harmony/` | 鸿蒙架构、构建、组件和截图证据 |

## 3. UI 组合

`Index.ets` 只负责页面骨架、交互状态和弹层顺序：

1. 固定 `QhTopBar`。
2. 可滚动 Gallery 分区：基础按钮、选择与输入、导航、反馈、业务组件、日期与时间。
3. 固定 `QhBottomBar`。
4. 独立 `Stack` 弹层：Dialog、Sheet、DatePicker、TimePicker 和 Snackbar。

页面分区标题和顶部说明分别拆到 `GalleryChrome.ets`，避免主页面继续膨胀。
`QhButton`、`QhTextField`、`QhTaskRow` 等可复用组件不依赖页面状态，只通过
`@Param` 接收输入，通过 `@Event` 回传操作。

状态管理使用 V2：

- `@Local` 保存当前页面交互状态；
- `@Param` 接收主题和固定数据；
- `@Event` 发送点击、选择、关闭等一次性动作；
- 不在 `build()` 中访问数据库、网络或文件。

## 4. 主题和系统栏

`QinghuiTheme.ets` 从 `design/tokens.json` 映射语义颜色、字号、间距、圆角、控件
尺寸和动效时长。页面和组件不得写裸颜色、裸圆角或裸动效时长；
`scripts/check-gallery.mjs` 会扫描主题文件以外的 ETS 源文件。

浅色和深色只通过语义 token 切换。Gallery 切换主题时同时调用
`setWindowSystemBarProperties()` 更新状态栏底色和图标对比色。当前窗口内容默认
位于系统状态栏下方，页面顶部 `QhTopBar` 不重复消费状态栏 inset。

模拟器使用手势导航时，最底部的手势条区域由系统窗口管理，`navigationBarColor`
不一定覆盖该区域；这属于 `design/parity/README.md` 允许的平台差异，不作为
应用页面缺失 inset 处理。

## 5. 固定验收数据

`GalleryData.ets` 镜像共享文件 `design/parity/gallery-data.json` 的可见文案。
任务行额外映射日期、标签、优先级和分类 badge，但标题、备注、空态、弹窗和
Snackbar 文案仍来自共享固定数据。

`scripts/check-gallery.mjs` 在存在 `main` 引用时读取
`main:design/parity/gallery-data.json`，避免 Harmony 分支尚未合并共享文档时
误报；独立检出没有 `main` 时回退到当前工作树。脚本同时检查 32 个浅色、深色和
清辉品牌语义颜色是否已进入主题层。

## 6. 弹层和交互

所有品牌弹层都使用页面内 `Stack` 和项目自有组件，不调用系统默认
`AlertDialog`、`Toast` 或皮肤：

- Dialog：遮罩、22 圆角、标题/正文/操作区。
- Sheet：底部对齐、顶部 22 圆角、拖拽条和关闭按钮。
- Snackbar：反色容器，位于固定底栏上方。
- DatePicker：月历网格、月份切换、选中/今天状态。
- TimePicker：小时和分钟滚轮、选中高亮条。

DatePicker 和 TimePicker 只用于 Gallery 验收，尚未接入任务编辑或提醒链路。

## 7. 性能等级

Gallery 是静态组件验收页，按 `docs/PERFORMANCE.md` 属于 Tier C：

- 固定 4 条任务数据，没有数据库、网络或长列表；
- 不运行 Android 的 500 条任务基准；
- 验收重点是构建、安装、启动、主题切换、滚动和弹层交互；
- 后续进入真实任务列表、月历或矩阵后，必须重新按 Tier A/B 评估。

## 8. 后续边界

下一阶段接入真实业务前需要补充：

- `Navigation`/`NavPathStack` 和多主分区路由；
- `RelationalStore` 任务模型、迁移和 repository；
- HTTP 会话、revision 同步、冲突和账号切换；
- 通知代理提醒、后台任务和 Form Kit；
- Hypium/UI 自动化和 200% 字体、无障碍验收。
