# M14 HarmonyOS 任务页、抽屉与矩阵对齐

## 1. 范围

本轮以 Android 1.2.0 正式界面为唯一基准，对齐 HarmonyOS：

- 今天、收集箱、未来 7 天、清单/项目任务页；
- 侧边抽屉；
- 矩阵四象限。

只修改 HarmonyOS 平台实现与 Harmony 平台文档，没有修改 Android、数据库字段、
同步/提醒/备份协议、共享设计 token 或 `prototype/index.html`。

## 2. 实现结果

### 任务页

- 新增 `TaskPageHeader`，今天页为 56vp 标题行 + 日期/待完成行；
- 收集箱、清单和全部任务只在页头内保留一条 46vp 筛选栏；
- 未来 7 天改为单个蓝色区段，范围覆盖明天到第 7 天；
- 区段卡统一 18vp 圆角，任务行最小 56vp；
- 今天页恢复 Android 同款“已完成 N”折叠卡；
- 任务行补齐日期、优先级、提醒、重复、检查项、标签和链接元信息，并支持换行；
- 空态文案、图标和蓝色/绿色区段点与 Android 对齐。

### 抽屉

- 宽度 328vp，右侧 24vp 圆角；
- 品牌区 44vp logo、搜索和设置图标；
- 分类快捷入口 68×72vp，最大字号 104×92vp；
- 收集箱、今天、未来 7 天、已完成计数；
- 保存筛选器、我的清单和管理入口；
- 底部只保留一个居中的“管理”入口，tune 图标 18vp。

### 矩阵

- 页头 64vp，副标题使用 Android 同款 11vp 字号；
- “全部来源”与分类 chip 支持多选；
- 四象限 22vp 圆角、18% 强调色描边、8vp 间距；
- 象限与筛选条之间保留 12vp；
- 任务卡 64vp 最小高度、3vp 左侧色条、正常两行/最大字号六行标题；
- 独立象限滚动和切 Tab 后位置恢复。

## 3. 并排证据

证据目录：

```text
docs/harmony/evidence/page-parity/task-drawer-matrix/
```

覆盖 `light`、`dark`、`font200` 三种状态，以及 `today`、`drawer`、`inbox`、
`matrix`、`upcoming` 五个页面，共 15 张 Android/Harmony 并排图。

关键量测（Android / Harmony，vp）：

| 项目 | Android | Harmony |
| --- | --- | --- |
| 今天页头底边 | 129 | 127 |
| 今天首卡顶边 | 145 | 141 |
| 今天页头到首卡 | 16 | 14 |
| 收集箱页头底边 | 151 | 141 |
| 收集箱首卡顶边 | 158 | 149 |
| 未来页头底边 | 103 | 97 |
| 未来首卡顶边 | 110 | 104 |
| 矩阵页头底边 | 169 | 162 |
| 矩阵第一象限顶边 | 180 | 173 |
| 矩阵页头到象限 | 11 | 11 |
| 抽屉宽度 | 327 | 327 |
| FAB 右间距 | 19 | 20 |
| FAB 与底栏上缘间距 | 22 | 23 |

`verification.json` 同时记录全部截图 SHA-256、检查项、组件差异、残余项和
`behavior-verification.json` 的最终汇总状态。

## 4. 设备交互验收

在 HarmonyOS `127.0.0.1:15556`、`390×844` 完成：

- 完成 + 撤销；
- 筛选应用 + 重置；
- 今天/未来 7 天/矩阵/任务视图切换；
- 抽屉打开 + 遮罩关闭；
- 任务行跨 Tab 保留；
- 任务列表滚动位置恢复；
- 矩阵第一象限独立滚动、第二象限不动、切 Tab 后位置恢复；
- 最大字号下今天标题、筛选、任务标题、抽屉入口和矩阵标题在视口内。

最终 `behavior-verification.json` 为 `status=complete`、`pass=true`，并已汇总进
主 `verification.json`。

## 5. 门禁

- `node scripts/check-gallery.mjs`：通过；
- `./scripts/verify-behavior-vectors.sh`：25/25，负样本全部拒绝；
- Hypium：165 个源码用例通过；
- Debug HAP 构建、签名、安装和启动通过；
- 签名 HAP：`harmony/build/debug-signing/entry-default-signed.hap`；
- HAP SHA-256：`f3ff8b5c72869c8af1d6da26ff9e2557cacdc801aeca96bce46bcf1f6c46cd78`。

## 6. 残余

- 真机未复验；
- Android 状态栏约 48vp，HarmonyOS 约 39vp；
- HarmonyOS API 26 最大有效字体缩放约 1.45，Android 为 2.0；
- HarmonyOS 本地项目模型没有 color 字段，项目点使用主色；
- 矩阵搜索沿用全局任务搜索，未按矩阵筛选联动；
- 中文字体栅格化、系统状态栏图标和导航栏 inset 保留平台差异。

## 7. 提交

本轮拆分：

1. `2a50b5c` `界面：对齐任务页与抽屉`
2. `c9f1085` `界面：对齐矩阵`
3. `6d4c3b9` `测试/证据：补充任务页矩阵并排验收`
4. `文档：记录 M14 对齐结果`（本提交）
