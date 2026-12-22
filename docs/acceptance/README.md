# 分平台逐页验收

本目录是清辉清单 Flutter 版相对原 Android 行为的逐页设备验收协议。当前整改分支只完成主机与 Widget 回归，未重新构建 APK，也未执行设备复验；iOS 与鸿蒙保留相同场景、动作和状态骨架，全部保持未执行。

## 基线

- Flutter 目标：当前整改分支 `fix/review-remediation`，起始源码基线 `edc6255`；已包含 `b65db5b`（外部日程详情与时间轴排期）、外观/看板/日历展开及 `97d4d78`（日历投影缓存与异步搜索）等后续实现，尚未基于当前分支重新构建 APK 或做设备复验。
- 历史设备基线：第二轮最终 debug APK SHA-256 为 `8979fffefc011f6f3c47dca54f47315ae0ec6f39192890227cece3ac11a28943`（Flutter `a99b584` 叠加当时修复）；首轮 `3a6810c` debug APK SHA-256 为 `c2ca3febcdcc93ad5e8fe0d64fbd525a85ad1c09353fc135e2e96cd5698dc57d`。两轮记录保留在 `ANDROID.md` 的历史基线中，不作为当前分支的通过证据。
- Android 参照：旧仓库当前源码快照 `b8104e03`，包内声明 `1.11.0 (59)`；该提交不是 `v1.11.0` 发布 tag，历史视觉基线也不作为本批证据。
- `design/parity/interaction-journeys.json` 记录的 `726abec0 / 1.10.0 (58)` 是历史登记；本批以当前源码与注册表为准，并在落表时保存两端 APK SHA-256。
- 设备：当前分支未启动设备或模拟器；历史两轮使用独立 API 36 模拟器，逻辑视口 390×844（1170×2532 / 480 dpi），串口 `emulator-5558`，未操作 `emulator-5554`，不修改用户已有 AVD 数据。
- 主机证据：`A-HOST-01`（定义于 Android 表）只证明当前分支 `./scripts/check.sh` 通过（Flutter 实际 457 项、69 个测试文件、448 项声明、2515 个断言、87 个行为向量与 142 个交互样例），不能替代设备逐页验收。
- 数据：仅用 `design/parity/fixtures.json` 与同源版本化合成验收数据包；真实任务、API Key、个人备份和截图均不进入仓库。

## 注册表覆盖

| 项目 | 数量 | 说明 |
| --- | ---: | --- |
| 页面/场景 | 47 | 39 个 scenes + 8 个 additional |
| 注册动作 | 165 | 分组动作在 `design/parity/acceptance-inventory.json` 中继续展开 |
| 补充交互 | 137 | 来自旧端源码、可见控件和系统入口，三端同列 |
| presentation 定义 | 16 | 15 个当前引用、1 个历史未引用 |
| 原生目的地映射 | 13 | 归并到 10 个场景 |
| 跨场景交互观察 | 26 | 来自 `interaction-journeys.json` 的全部 examples |

## 状态口径

每个关键项使用 `实现：`、`执行：`、`证据：` 三个字段。实现状态：待判定 / 已实现 / 差异 / 未实现 / 暂缓 / 不适用。执行结果：未执行 / 通过 / 失败 / 阻塞 / 暂缓 / 不适用。

- `通过` 只能与“已实现”组合，且必须有非空证据编号。
- 实际观察到偏差：实现=`差异`、执行=`失败`。
- 无法通过正常入口触发：执行=`阻塞`，写明缺什么前置条件。
- ADR 范围外：实现=`暂缓`、执行=`暂缓`，引用 ADR 0005。
- 页面或状态不存在或不适用：填写理由，不能不留说明。
- 任何勾选 `[x]` 的行都必须包含证据编号；无证据不得勾选。

## Android 证据规则

截图、录屏、控件树和临时服务文件只保存在本机被 Git 忽略的 `build/acceptance/android/` 目录，仓库只写相对证据编号（如 `A-work-01`）。

手势使用 `DOWN → MOVE → sleep 停住 → 反向 MOVE → UP/CANCEL` 的独立序列，至少记录首帧、按住/峰值、取消、稳定、返回五类状态；预测性返回使用真实边缘拖动，不以 `keyevent 4` 代替。每个破坏性动作先重置到声明的种子。

能正常构造的页面才执行；需要写库、隐藏入口或修改冻结 APK 才能构造的状态保持阻塞。先验证隔离本地服务的 HTTPS/CA 连通性和 Flutter 语义可见性，不以 UIAutomator 节点代替真实 TalkBack。

## Presentation 与检查点

<!-- presentation:taskHome -->
- `taskHome` — 侧栏日程范围：按稳定 ID 替换任务主页，返回交给系统，冷启动恢复所选范围。
  - 检查点：`source`=从侧栏点实际范围；`settled`=选中项、标题、结果对应；`returned`=系统返回落点；`restored`=重开后所选范围
<!-- presentation:mainTab -->
- `mainTab` — 主分区：保留分区内容和滚动，仅一个选中项。
  - 检查点：`source`=原分区和滚动位置；`firstFrame`=单一选中态、正文即时切换；`restored`=切回来源保留位置
<!-- presentation:childPage -->
- `childPage` — 整屏子页：压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
  - 检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
<!-- presentation:taskDetail -->
- `taskDetail` — 本地任务详情：阅读面板以连续进度展开；进入编辑后由同一草稿持有修改和保存。
  - 检查点：`source`=对象标识与来源位置；`firstFrame`=阅读首帧和初始高度；`entering`=背景原位变暗，白卡独立移动；`held`=手指按住时的高度；`saving`=保存中的返回和输入；`returned`=最上层先退，来源仍处于原状态
<!-- presentation:formDialog -->
- `formDialog` — 居中表单：从当前来源打开；保存提交既有草稿，取消或返回回到来源。
  - 检查点：`source`=触发动作和已有值；`firstFrame`=正文与动作区一次出现；`waiting`=慢响应或保存中所见；`applied`=同一次提交只执行一次；`returned`=取消或返回原入口
<!-- presentation:inputSheet -->
- `inputSheet` — 上下文表单：一层底部表单持有草稿，取消恢复来源，提交成功一次。
  - 检查点：`source`=业务草稿与实际来源；`entering`=遮罩位置和面板初始运动；`keyboard`=可见输入行与面板位置；`applied`=应用结果已回到父草稿；`returned`=子层逐层返回，取消保留原值
<!-- presentation:menu -->
- `menu` — 对象命令：按钮拥有锚点和焦点；依据动作和外观设置选锚定菜单或操作表。
  - 检查点：`source`=菜单对应记录与触发按钮；`firstFrame`=菜单的锚点与点按区域；`selected`=只作用于所选记录；`returned`=关闭后焦点和原选择
<!-- presentation:choiceDialog -->
- `choiceDialog` — 选择与确认：一个模态宿主负责遮罩、焦点、返回和单次确认。
  - 检查点：`source`=初始确认目标或选择值；`firstFrame`=标题与可执行动作；`applied`=单次确认的结果；`returned`=取消或系统返回保持旧值
<!-- presentation:readDialog -->
- `readDialog` — 只读详情：各来源交给同一个宿主展示，保留全文与来源；关闭回到原记录。
  - 检查点：`source`=从两个真实入口打开同一对象；`firstFrame`=来源及完整正文；`settled`=长正文可读到末尾；`returned`=关闭回原查询、列表或日期
<!-- presentation:inlineSearch -->
- `inlineSearch` — 原位搜索：保留所在分区、范围、查询、结果滚动与返回来源。
  - 检查点：`source`=原页面、筛选与查询；`settled`=切范围只更新结果，两个区段均可点；`returned`=保留原范围或返回实际来源
<!-- presentation:inline -->
- `inline` — 页面内部内容：由父页面持有选择；内部展开和滚动保留来源节点。
  - 检查点：`source`=父页面、选中项与滚动；`held`=可直接拖动时的中间位置；`settled`=更新后的内容和结果；`returned`=关闭或退出局部状态后恢复父页
<!-- presentation:drawer -->
- `drawer` — 侧栏：一个进度驱动内容与遮罩，拖动可暂停和反向。
  - 检查点：`source`=原任务主页；`held`=侧栏、正文和遮罩同进度；`cancelled`=回拖取消位置；`settled`=点范围后的主页；`returned`=系统返回正确层级
<!-- presentation:gallery -->
- `gallery` — 组件演示：固定样例用于检查视觉状态。
  - 检查点：`source`=演示入口；`settled`=组件默认、选中及禁用状态
<!-- presentation:systemWidget -->
- `systemWidget` — 桌面卡片：使用系统卡片生命周期，通过产品入口落到对应任务。
  - 检查点：`source`=系统卡片入口与对象；`settled`=已到达对应任务或快速录入；`returned`=按平台返回约定结束
<!-- presentation:windowPage -->
- `windowPage` — 窗口整屏页：覆盖底栏的窗口级整屏页，取消或保存后回到助手，返回不保留未保存改动。（历史定义，当前 47 场景未引用，不映射为独立页面）
  - 检查点：`source`=助手页齿轮与当前设置；`firstFrame`=覆盖底栏的整屏页、取消与保存；`applied`=保存后运行时按需重载；`returned`=取消或保存回到助手
<!-- presentation:assistantPage -->
- `assistantPage` — 助手整屏子页：在助手主分区内替换会话内容的整屏子页，打开时隐藏底栏；不使用窗口、蒙层或弹窗圆角，返回恢复会话、滚动位置和输入草稿。
  - 检查点：`source`=助手会话与触发控件；`firstFrame`=替换会话的整屏页与安全区；`held`=返回手势中的页面位移；`returned`=会话、滚动位置与输入草稿恢复

## 原生目的地映射

<!-- destination:settings:settings -->
- `settings` → 场景 `settings`
<!-- destination:appearance:appearance -->
- `appearance` → 场景 `appearance`
<!-- destination:tabs:settingsOptions -->
- `tabs` → 场景 `settingsOptions`
<!-- destination:monthDisplay:settingsOptions -->
- `monthDisplay` → 场景 `settingsOptions`
<!-- destination:completedOptions:settingsOptions -->
- `completedOptions` → 场景 `settingsOptions`
<!-- destination:recentlyDeletedOptions:settingsOptions -->
- `recentlyDeletedOptions` → 场景 `settingsOptions`
<!-- destination:externalCalendar:external -->
- `externalCalendar` → 场景 `external`
<!-- destination:templates:templates -->
- `templates` → 场景 `templates`
<!-- destination:recentlyDeleted:trash -->
- `recentlyDeleted` → 场景 `trash`
<!-- destination:weeklyReview:review -->
- `weeklyReview` → 场景 `review`
<!-- destination:dayPlan:plan -->
- `dayPlan` → 场景 `plan`
<!-- destination:management:manage -->
- `management` → 场景 `manage`
<!-- destination:completed:archive -->
- `completed` → 场景 `archive`

## 平台文件

- [Android](ANDROID.md)
- [iOS](IOS.md)
- [鸿蒙](HARMONYOS.md)

## 校验

```sh
dart run tool/check_acceptance_docs.dart --check
dart run tool/check_acceptance_docs.dart --update-summary
```

校验器检查精确集合、动作归属、补充交互、手势、presentation、目的地映射、跨场景观察、状态组合、证据要求和自动统计；只校验结构，不因存在未执行项失败。
