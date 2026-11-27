# 双端界面基础

本批定义页面怎样使用公共基础，并把规则接入现有生产入口。后续逐项比较 Android 与 HarmonyOS 的交互时，使用同一份数据和同一条入口序列，保存各阶段的实际结果。

## 安卓参照

本批固定参照 Android 1.7.8（41），实现分支 `ccd1ede`。安装包摘要见[交付记录](DELIVERY.md#鸿蒙-022-与安卓-178-试用)，程序可读的版本在 [interaction-journeys.json](../design/parity/interaction-journeys.json)。选择需要追平的产品动作时，先运行参考包，从真实页面进入，再用对应代码、控件树和画面定位决定。新的设计确认后更新该功能的参照提交、试用包和实际动作。Gallery 可以核查控件状态。

## 四层责任

| 层 | 代码与责任 | 新功能怎样接 |
| --- | --- | --- |
| 共享规则与可观察契约 | `design/tokens.json` 管视觉时长、尺寸和角色。`interaction-rules.json` 管纯交互决定及调用位置。`presentations.json`、`actions.json` 管场景和操作入口。`interaction-journeys.json` 管需要观察的阶段。 | 从已认可的安卓路径确定事件、输入标识、接受条件及可观察结果。结果应相同的纯决定加入共享规则，独立样例在 `interaction-cases.json`。 |
| 应用与数据 | 应用宿主保管来源路由、页面状态和反馈会话。任务完成的目标包含根任务 ID 及可选实例原日期。实际写入由工作区绑定的 repository 在事务中执行。 | 业务动作把稳定标识、当前值和必要回调交给这一层。取消应用只丢弃局部草稿。写入、刷新、通知和同步继续使用各平台已有服务。 |
| 原生宿主和组件 | Android 的 Compose Dialog、Insets、预测返回和动画；HarmonyOS 的 ArkUI `NavDestination`、`ChildNavigation`、模态层与帧回调。品牌组件继续使用各端 `Qh*`。 | 通过公共宿主按角色显示内容。宿主管固定遮罩、面板位移、键盘占用和最上层返回。系统触摸和键盘保持原生。 |
| 页面组合 | 页面传业务数据、来源、内容槽及回调。草稿只在相应操作会话内存活。 | 复用现有 `Qh*`、业务组合和宿主，用页面测试证明上层没有绕开。新增临时表单复用同一角色，而新行为先列出共享决定与实际入口。 |

```mermaid
flowchart LR
    Ref["安卓参考包与真实操作"] --> Spec["共享规则与验收阶段"]
    Spec --> K["生成的 Kotlin 决策"]
    Spec --> H["生成的 ArkTS 决策"]
    K --> A["Compose 宿主与任务命令"]
    H --> HM["ArkUI 宿主与工作区事务"]
    A --> Page["产品页面和来源恢复"]
    HM --> Page
    Spec --> Tests["同组期望与双端走查"]
```

## 生产接入

- **快录与编辑中的排期。** 两个来源都调用各自同一个排期组件。内嵌日历、日期快捷项和开始日期子选择器走同一草稿更新；`QhInteractionRules` 决定结束日是否随开始日移动，并检查规范化日期和时间的先后关系。浏览月份只移动日历视口。取消结束日期或时间段子层保留当前排期草稿。
- **底部表单。** 安卓的快录、排期、检查项、任务快捷操作、筛选和重复均用 `QhBottomFormHost`，各调用点传入原遮罩、空白处关闭规则和键盘布局。鸿蒙经 `QhFormHost`、`QhModalFrame`，底部表单的遮罩单独渐入，卡片按自身高度位移。日期、时间、检查项等子层只关闭当前层，父层接收已确认的草稿结果。快录交给完整编辑后，以原来的上下文打开，保存期间拦截重复提交与返回。
- **主月历。** 选到借位日时只更新选中日和当前月份。展开后的换选保留首次锚点，收起动画结束后释放。纯决定在两端调用共享函数。Pager、手指进度和画面位置仍由平台执行。
- **完成与撤销。** 两端同样辨识普通任务和重复实例。鸿蒙任务列表、日历、支持完成的搜索结果和归档共用完成入口。撤销回执保存原始目标、工作区代次及已写版本。后续任务版本或工作区改变时，旧撤销不会重写。短提示时长取共享规则，安卓使用原生 Snackbar 的 Short 与无障碍调节。

## 更新与核对

在共享设计根目录维护规则后，在各自的功能分支重新生成。运行：

```sh
python3 tools/generate_ui_interactions.py android --root ../android --design-root . --write
python3 tools/generate_ui_interactions.py harmony --root ../harmony --design-root . --write
python3 tools/check_ui_presentations.py android --root ../android --design-root .
python3 tools/check_ui_presentations.py harmony --root ../harmony --design-root .
python3 tools/ui_journeys.py calendar
```

`../android`、`../harmony` 示例指平台工作树，可指定绝对目录。两端构建检查共享规则和生成代码是否一致，并检查生产函数确实引用该规则。条件表达式在生成器中各写一次，输出时只适配两种语言的语法。生成的 JVM 与 Hypium 用例各执行同一组独立预期。两个端同时出现同一错误时，仍能被原始样例拦住。新增实际入口用现有动作登记方式定位到明确的函数和分支。

`ui_journeys.py` 可列出 38 个外观场景和 8 个补充场景。对选定场景输出安卓参照、两端生产调用、动作及需要观察的阶段。后续 Agent 从这个目录出发，先找到在用界面，再测状态差异。源码接线、模型用例和设备结果是三类独立证据。

### 比较设备结果

以同一固定日期、测试数据、字号主题和窗口尺寸走查两端，使用真实入口。保留控件树、截图、录屏或脚本断言日志。每份设备报告在设备制品目录放 JSON，记录稳定值和同目录可检查的制品。

```json
{
  "scene": "calendar",
  "platform": "android",
  "commit": "<实际代码提交>",
  "build": "<实际安装包版本与摘要>",
  "device": "<独立验收设备>",
  "fixture": "month-home-2026-10/390x844/standard/light",
  "observations": {
    "source": {"value": "2026-10", "artifact": "start.json"},
    "held": {"value": "横向跟手，网格纵坐标稳定", "artifact": "held.mp4"},
    "settled": {"value": "2026-11", "artifact": "settled.json"},
    "returned": {"value": "2026-11，收起当天面板", "artifact": "back.json"}
  }
}
```

```sh
python3 tools/ui_journeys.py calendar --compare /path/android.json /path/harmony.json
```

`value` 使用同一口径表达真实观察，例如源对象 ID、当前年月、原筛选、菜单锚点或草稿变化。必要的尺寸差异写在制品中。比较工具要求两端报告齐全、输入一致、各阶段有可读制品，并列出结果值不同的阶段。逐帧、手感和系统焦点仍从设备制品核对。常规验收使用小组数据，集中跑受影响的操作。

## 新入口的回归依据

在动作表登记入口、宿主和关闭规则。在共享决定已有多个调用点时，给每条会修改草稿或工作区的路径登记接线，并在对应验收阶段记录结果。维护者新增表单时直接使用现有窗口或底部宿主，可沿同一场景记录核对返回和焦点。两端运行结果在交付说明关联构建和证据。

## 本批本地验证

- 共享脚本的 14 项测试通过。两端生产接线核对 38 个外观场景、8 个补充入口和 45 项登记动作。19 个共享案例具有固定输入和独立期望。
- 安卓实现 `f6a14dd` 完成 Debug 构建、146 项 JVM 测试及 Lint。独立 `emulator-5588` 的三项设备用例通过。实际任务添加入口走到排期的结束日期，系统返回先到排期，再到快录。
- 鸿蒙实现 `e40f0e2` 完成 Hvigor 构建和 277 项 Hypium 测试。独立 `127.0.0.1:15560` 验证任务详情和快录的排期进入、退出，以及点空白处继续留在排期与月份往返。最内层返回和普通/重复完成撤销的设备结果单独登记。
- 安装包摘要、控件树和设备结果归档在鸿蒙工作树的 `harmony/build/ui-foundation/evidence/`。源码登记与设备证据各自记录供下一轮对照。
