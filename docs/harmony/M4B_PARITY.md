# HarmonyOS M4b 图标与视觉一致性

## 1. 范围

本波只处理 M4b 视觉一致性：

- 共享 SVG 图标接入；
- Gallery 组件目录壳；
- 空态语义图标；
- 200% 系统字体适配；
- 剩余 P1/P2 复核。

没有扩展业务字段，也没有合并 `harmony` 到 `main`。

## 2. 共享图标

- 源：`design/icons/icons.json` 与 `design/icons/svg/`；
- 覆盖：46/46；
- 生成：`harmony/scripts/generate-icons.mjs`；
- 页面入口：`QhIcon`；
- 兼容层：`QhGlyph` 只保留旧名映射，页面/组件调用为 0；
- 线宽：统一 `24 × 24 / 2px / round`；
- 颜色：通过 `DrawingColorFilter(SRC_IN)` 动态着色。

高频缺口已全部覆盖：`reminder`、`repeat`、`pin`、`link`、`settings`、
`filter`、`sort`、`checklist`、`tag`、`completed`、`edit`、`delete`、
`flag`、`folder_open`。

详细来源、生成规则和新增流程见 `ICON_SOURCES.md`。

## 3. Gallery

`GalleryAbility` 是独立组件目录，不是产品页：

- 不常驻底栏；
- 无品牌 hero；
- 无产品式顶栏和产品操作；
- 仅保留紧凑的“组件/图标”和“浅/深”切换；
- 组件顺序为 01 基础按钮、02 选择、03 输入、04 导航、05 反馈、
  06 业务、07 日期时间；
- 图标总览是独立 `08` 视图，不改变组件目录顺序。

## 4. 空态

`QhEmptyState` 现有参数：

- `iconKind`：语义图标名；
- `icon`：显式图标名，优先于 `iconKind`；
- `tone`：普通或危险色；
- 固定 72 圆底、28 图标、标题/正文层级。

映射：

| 场景 | 图标 |
| --- | --- |
| 今天空态 | `today` |
| 收集箱空态 | `inbox` |
| 清单空态 | `folder_open` |
| 读取错误 | `close` + danger tone |

## 5. 200% 字体

发现并修复 `AppScope/app.json5` 未跟随系统字体的缺口：

- 新增 `AppScope/resources/base/profile/configuration.json`；
- `fontSizeScale = followSystem`；
- `fontSizeMaxScale = 2`；
- `QhTopBar` 改为最小高度 + 自适应副标题；
- Gallery 分组标题允许两行，不再固定 40 高；
- 图标诊断标签最大 1.2 倍，避免 200% 下互相挤压。

200% 截图覆盖 Gallery、今天、快速录入、编辑器和空态。主标题、日期、计数、
保存入口和组件说明均可见。

## 6. 验收

```bash
cd harmony
node scripts/check-gallery.mjs
./scripts/build-sign-install.sh
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

设备：`127.0.0.1:15556`，`1170 × 2532 / 480dpi / 390 × 844vp`。

结果：

- 共享 SVG：46/46；
- QhGlyph 页面临时覆盖：0；
- Hypium：48/48 通过；
- HAP 构建、签名、安装、启动通过；
- 所有证据同时保留原图和 `-390.png`。

## 7. 残余

- 系统状态栏、导航栏和手势条保留平台样式，属于 `ALLOWED`；
- 中文字体栅格化差异属于 `ALLOWED`；
- 长备注在任务行仍按单行摘要展示，完整内容在编辑器可见；
- 周/三日/日/年/列表日历视图、通知、账号/HTTP 同步和 Form Kit 不在 M4b 范围。
