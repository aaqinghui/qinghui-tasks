# M4a Parity Fix 证据

## 视口

- 目标：`127.0.0.1:15556`
- 原图：`1170 × 2532`
- density：`480`（3.0×）
- 逻辑视口：`390 × 844 vp`
- 归一化图：`390 × 844`

## 数据

业务任务来自 `design/parity/fixtures.json`：

```bash
export QH_HDC_TARGET=127.0.0.1:15556
python3 harmony/scripts/seed-parity-fixture.py today
python3 harmony/scripts/seed-parity-fixture.py quickAdd
python3 harmony/scripts/seed-parity-fixture.py editor
```

快速录入截图中的标题为审计固定输入：

```text
明天18:00整理本周项目计划 #本周 !高
```

## 文件

| 文件 | 覆盖 |
| --- | --- |
| `quick-add-parsed` | 日期、时间、优先级、标签 chips 和净标题 |
| `editor-sheet-top` | 遮罩、拖拽条、图标工具位、日期/时间 pill、checkbox |
| `editor-advanced` | 结束字段、父任务、看板、链接和重复 |
| `today-sections` | 连续区段 Surface、页头字号和 tint 分类 badge |

每个名称同时提供无后缀原图和 `-390.png`。
