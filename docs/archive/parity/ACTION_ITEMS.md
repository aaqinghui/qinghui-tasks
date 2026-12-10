# 双端并排审计行动项

来源：Android 第六波并排审计（`docs/android/PARITY_DIFF.md`）。
状态：`TODO`、`DOING`、`DONE`、`ALLOWED`。

## P0

| 项 | 状态 | 行动 |
| --- | --- | --- |
| 390×844 逻辑视口 | DONE | Harmony 截图改为真实 390 宽逻辑视口，记录物理尺寸/density/vp |
| 固定 fixture | DONE | 两端 seed 读取 `design/parity/fixtures.json`，禁止手写任务 |
| 快速录入解析 | DONE | 移植中文日期/时间/标签/清单/优先级解析和可编辑 chip |
| 编辑器 Sheet 容器 | DONE | Harmony 改为底部 Sheet + 遮罩 + 28 圆角 + 拖拽条 |
| 编辑器字段闭环 | DONE | 补检查项、标签、提醒、链接、父任务、看板、结束时间、未保存确认 |

## P1

| 项 | 状态 | 行动 |
| --- | --- | --- |
| 今天区段容器 | DONE | 区段头与任务体合并为连续 Surface，12dp 区段节奏 |
| 页头字号 | DONE | 标题 21/27、副标题 13/18 + `mutedStrong` |
| 分类 badge | DONE | 浅色分类 tint 填充，无边框；Gallery 与实页共用 |
| 编辑器控件语言 | DONE | 顶部图标工具位、48 高日期/时间 pill、完成 checkbox |
| Gallery 壳 | DONE | 独立 `GalleryAbility`；无底栏/品牌 hero/产品顶栏，按 01–07 组件目录重排 |
| 共享 SVG 图标 | DONE | 49/49 语义资源，统一 `QhIcon`；页面 `QhGlyph` 临时覆盖 0 |

## P2

| 项 | 状态 | 行动 |
| --- | --- | --- |
| 空态语义图标 | DONE | `QhEmptyState` 支持 `iconKind/icon/tone`；今天 today、收集箱 inbox、错误态红色 close |
| Glyph 线宽 | DONE | 49 个共享 SVG 统一 24×24、2px、round cap/join；手绘箭头已退出页面 |
| 系统栏 | ALLOWED | 保留平台状态栏/导航栏/手势条 |
| 字体栅格化 | ALLOWED | 先修 390 逻辑视口和统一字体，再接受抗锯齿差异 |

## 完成门禁

每项 Harmony 修复后重新运行：

```bash
cd harmony
node scripts/check-gallery.mjs
python3 scripts/capture-m4b-evidence.py
```

只有 P0/P1 清零，且 P2 只剩系统栏和字体栅格化时，页面视觉才可标记
`DONE`。

当前状态：P0/P1 清零；P2 仅保留 `ALLOWED` 的系统栏和字体栅格化。证据位于
`docs/harmony/evidence/parity-fix/m4b/` 与
`docs/harmony/evidence/parity-fix/icons/`。
