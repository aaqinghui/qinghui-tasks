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
5. 图标必须来自同一套仓库 SVG 导出；Android 当前 Material 图标只作为临时源，
   接入 iOS/HarmonyOS 前导出为同一套资源，不在产品界面改用 SF Symbols 或
   HarmonyOS SymbolGlyph。
6. 高频日期/时间选择器优先自绘统一滚轮；系统权限、分享、文件选择等
   平台级 UI 保持原生，不属于品牌界面一致性范围。

## 生成目标

后续加入生成器后，至少产出：

- Android：`app/src/main/java/com/qinghui/tasks/ui/design/QinghuiTokens.kt`
- iOS：`ios/QinghuiTasks/Sources/QinghuiTasksApp/QinghuiTokens.swift`
- HarmonyOS：`harmony/entry/src/main/ets/design/QinghuiTokens.ets`

生成文件不得手改；CI 或本地检查应验证生成结果与 `tokens.json` 一致。
