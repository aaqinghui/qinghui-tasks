# HarmonyOS 共享 SVG 图标

## 1. 单一来源

图标源文件是仓库根目录的 `design/icons/icons.json` 与 `design/icons/svg/`。
本轮接入 46 个语义图标，全部保持：

- `24 × 24` 画布；
- `2px` 线宽；
- `round` 线帽与连接；
- `fill="none"`、`stroke="currentColor"`；
- 语义名与 `icons.json` 完全一致。

来源为 Material Symbols Rounded 400，包版本 `@material-symbols/svg-400 0.49.0`，
许可证为 Apache-2.0，许可证全文位于 `design/icons/LICENSE-APACHE-2.0`。

## 2. 生成链路

```bash
cd harmony
node scripts/generate-icons.mjs
node scripts/check-gallery.mjs
```

生成器会校验 SVG 基线，并产生两类确定性产物：

| 产物 | 用途 |
| --- | --- |
| `entry/src/main/resources/base/media/qh_icon_<semantic>.svg` | HarmonyOS media 资源 |
| `components/QhIconCatalog.ets` | 语义名到 `$r('app.media.*')` 的静态映射 |
| `data/QhIconNames.ets` | 46 个语义名、数量和源清单哈希 |

页面只能通过 `QhIcon` 使用媒体资源：

```ets
QhIcon({
  name: 'reminder',
  color: qhColors(dark).mutedStrong,
  iconSize: 24
})
```

`QhIcon` 使用 `DrawingColorFilter` 的 `SRC_IN` 混合模式着色。它适用于带 `stroke`
的 SVG，因此浅色、深色和选中态都使用同一份图标文件，不需要复制多套颜色资源。

## 3. 覆盖审计

当前结果：

| 指标 | 结果 |
| --- | --- |
| 共享语义图标 | `46 / 46` |
| SVG 资源 | 46 个，与源文件逐字节一致 |
| 页面/组件直接调用 `QhGlyph` | `0` |
| `QhGlyph` 角色 | 仅保留旧名称到语义名的过渡包装，不再覆盖产品界面 |
| 图标总览 | Gallery “图标”页，浅色/深色/200% 字体均有证据 |

审计列出的高频图标均已接入：`reminder`、`repeat`、`pin`、`link`、`settings`、
`filter`、`sort`、`checklist`、`tag`、`completed`、`edit`、`delete`、`flag`、
`folder_open`。

`check-gallery.mjs` 会拒绝以下情况：

- SVG 基线漂移；
- 语义名重复或缺少资源；
- media 资源与源 SVG 不一致；
- 静态映射或语义名清单过期；
- 页面和组件里再次出现 `QhGlyph(...)` 调用。

## 4. 新增图标

1. 先在 `design/icons/icons.json` 登记语义名、源文件和用途；
2. 将 `24 × 24 / 2px / round` SVG 放入 `design/icons/svg/`；
3. 运行 `node scripts/generate-icons.mjs`；
4. 运行 `node scripts/check-gallery.mjs`；
5. 在 Gallery 图标总览和对应页面完成浅色、深色与 200% 字体检查。

不要手改生成的 media 文件或 `QhIconCatalog.ets`，也不要在页面里直接引用
`app.media.qh_icon_*`。
