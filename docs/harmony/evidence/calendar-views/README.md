# M5 日历六视图证据

## 视口

- 设备：`127.0.0.1:15556`
- 原图：`1170 × 2532`
- density：`480`（3.0×）
- 逻辑视口：`390 × 844vp`
- 归一化图：`390 × 844`

## 固定数据

浅色和深色主路径来自 `design/parity/fixtures.json` 的 `calendar` 集合。
跨日截图在同一 fixture 上把两个任务的 `end_date` 扩展到连续日期，用于验证时间轴
连续条和列表逐日分组；共享 fixture 文件本身没有改写。

## 文件

| 文件 | 内容 |
| --- | --- |
| `list-light` | 当前月按日期分组 |
| `day-light` | 单日 24 小时时间轴、当前时间线 |
| `three-day-light` | 17–19 日三列时间轴 |
| `week-light` | 周一至周日七列时间轴 |
| `month-light` | 日程月历 |
| `month-simple-light` | 简约月历、分类圆点、选中日任务 |
| `year-light` | 12 个月点阵和任务计数 |
| `week-dark` / `day-dark` | 深色时间轴 |
| `blank-slot-create-light` | 13:00 空档带入快速录入 |
| `week-cross-day-light` | 连续跨日任务条 |
| `list-cross-day-light` | 跨日任务按覆盖日期重复分组 |
| `year-to-month-light` | 年视图点月进入月视图 |
| `list-empty-light` / `month-empty-light` / `year-empty-light` | 空态 |
| `list/day/three-day/week/month-font200` | 六视图 200% 字体 |
| `month-simple-font200` | 简约月历 200% 字体 |
| `year-font200-top/bottom` | 200% 年视图内部滚动 |

每个名称同时保留原始 PNG 和 `-390.png`。

## 复现

```bash
cd harmony
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/capture-calendar-view-evidence.py
python3 scripts/verify-calendar-views.py
```

脚本结束时把系统字体恢复到标准档，应用主题恢复浅色。
