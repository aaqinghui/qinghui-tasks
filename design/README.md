# 清辉设计系统源文件

`tokens.json` 是 Android、iOS 和 HarmonyOS 三端共享的设计令牌源文件。
颜色、字号、间距、圆角、控件高度、动效时长和断点不得在各端各写一套。

## 使用规则

1. 修改视觉先改 `tokens.json`，再重新生成或同步各端 token 文件。
2. 组件只允许读取语义 token，例如 `surface`、`ink`、`primarySoft`；
   页面不得直接写 `Color(0x...)`、`.blue`、`Color.Blue` 或系统默认强调色。
3. Android 的 `dp`、iOS 的 `pt`、HarmonyOS 的 `vp` 都映射逻辑尺寸；
   Android 的 `sp`、HarmonyOS 的 `fp` 映射字体尺寸。
4. 动态取色默认关闭。开启后属于平台个性化，不作为三端一致性验收基准。
5. 产品图标使用[语义清单与仓库 SVG](icons/README.md)。验收时核对语义名、路径与各端实际使用的映射。
6. Flutter 页面优先使用 Material 3 与成熟组件，只在 Android 参照要求连续拖拽、
   侧栏、月历或动效而平台组件无法表达时自建。系统权限、分享、文件选择等平台级 UI
   保持原生，不属于品牌界面一致性范围。

## 在本仓库查什么

| 范围 | 入口与职责 |
| --- | --- |
| 令牌与主题 | `tool/generate_design.dart` 从 `tokens.json` 生成 `lib/design/generated/qh_tokens.dart`；`lib/design/qh_theme.dart` 将其映射为 Material 3 主题。 |
| 共享组件 | `lib/design/qh_components.dart` 封装需要统一语义的控件；页面优先组合 Flutter 基础组件。 |
| 平台适配 | Android、iOS 与鸿蒙共享 Flutter 界面；系统能力入口分别在 `android/`、`ios/Runner/` 与 `ohos/entry/`，不另起一套品牌页面。 |

页面组合、交互顺序和返回目的地见[组件组合与交互](parity/ANATOMY.md#shared-flows)。改动颜色或几何值查本目录，改动页面行为查 [Android 视觉与交互参照](../docs/UI_PARITY.md)。
