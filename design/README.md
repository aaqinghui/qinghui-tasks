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
6. 高频日期/时间选择器优先自绘统一滚轮；系统权限、分享、文件选择等
   平台级 UI 保持原生，不属于品牌界面一致性范围。

## 到平台查什么

| 分支 | 入口与职责 |
| --- | --- |
| `android` | `app/src/main/java/com/qinghui/tasks/design/QinghuiTokens.kt` 映射基础令牌。`appearance/AppearanceCatalog.kt` 从随包的共享 JSON 读取 v2 角色圆角和间距。`design/QhButtons.kt` 等将角色应用到控件。 |
| `harmony` | `harmony/entry/src/main/ets/theme/QinghuiTheme.ets` 适配基础主题。生成的 `theme/AppearanceCatalog.ets` 映射 v2 目录与令牌，由原生组件读取。 |
| `main` 的 `ios/` | `ContentView.swift` 和 `TaskEditorView.swift` 是现有 SwiftUI 入口。原生品牌角色映射与相应组件待补。 |

页面组合、交互顺序和返回目的地见[组件组合与交互](parity/ANATOMY.md#shared-flows)。改动颜色或几何值查本目录，改动页面行为查[页面规范](../docs/DESIGN.md)。
