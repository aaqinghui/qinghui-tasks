# 清辉三端图标源

## 来源与许可

`svg/` 中的图标以 Google Material Symbols Rounded 400 为语义和几何参考，
按清辉的 24×24 网格、2px 线宽、圆端点和 2px 留白重绘。Material Symbols
使用 Apache License 2.0；完整许可见 `LICENSE-APACHE-2.0`。

来源包：

- npm：`@material-symbols/svg-400@0.49.0`
- 上游：Google Material Symbols / Material Design Icons
- 许可：Apache-2.0

不得把 TickTick/滴答清单的图标、截图、字体或专有素材复制进本目录。

## 文件结构

```text
design/icons/
  icons.json           # 语义名、SVG、用途、替代 Material 名称
  LICENSE-APACHE-2.0   # Apache 2.0 许可原文
  README.md            # 本文件
  svg/                 # 24×24 SVG 源文件
```

## 命名规则

- 语义名使用小写 `snake_case`，描述功能而不是形状。
- 同一功能只保留一个语义名；例如 `calendar` 同时替代 Filled/Outlined
  CalendarMonth。
- 方向箭头使用 `arrow_*`；展开/收起箭头暂用 `chevron_*`。
- 文件名与语义名一致，例如 `svg/more_vertical.svg`。

## 绘制规则

- 画布：`24 × 24`。
- 安全区：控制在 `2–22`，不贴边。
- 线宽：`2`。
- 端点：`round`。
- 转角：`round`。
- 默认无填充，只用 `currentColor` 描边。
- 同一组图标的视觉重心统一为画布中心；不允许因字号缩放改变线宽。

## 平台导出

- Android：`QhIcons.kt` 直接使用同一组路径构建 `ImageVector`，由 `QhIcon`
  负责 16/20/24/28dp 尺寸和 tint。
- HarmonyOS：按 SVG 生成 `.svg` media 资源，使用 `Image` 组件和 tint。
- iOS：按 SVG 生成 asset catalog，保留 `currentColor` 对应的 template mode。
- 启动图标：`tool/generate_app_icons.py` 从同一清辉卡片与对勾母版生成 Android、
  iOS 和鸿蒙的位图资源；Android 自适应前景与背景见 `android/app/src/main/res/`。

## 审核状态

- 共享源按 [icons.json](icons.json) 的语义名与 `svg/` 逐项对应。平台资源应从同一语义源导出，未经真机核对不宣称各端导出完成。
- `QhIcons.kt` 内部临时 Material 映射为 0。
- `tools/qh_usage_audit.sh` 继续分别统计页面层直接 Material Icons 导入和
  QhIcon 内部临时映射，防止后续回退。
