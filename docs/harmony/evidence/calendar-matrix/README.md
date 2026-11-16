# M3 日历矩阵视觉证据

## 视口

- 设备目标：`127.0.0.1:15556`
- 模拟器：`qinghui_parity_390`
- 物理分辨率：`1170 × 2532`
- density：`480`，即 `3.0 px/vp`
- 逻辑视口：`390 × 844 vp`
- 原始图：`1170 × 2532`
- 归一化图：`390 × 844`

原始图来自 `hdc shell snapshot_display`，没有裁剪状态栏或底栏。`-390.png`
仅按宽度等比归一化，高度仍为 844。

## 数据

所有业务任务来自 `design/parity/fixtures.json`，由
`harmony/scripts/seed-parity-fixture.py` 按页面子集写入。

```bash
export QH_HDC_TARGET=127.0.0.1:15556
python3 harmony/scripts/seed-parity-fixture.py today
python3 harmony/scripts/seed-parity-fixture.py calendar
python3 harmony/scripts/seed-parity-fixture.py matrix
```

## 文件

| 文件 | fixture screen | 说明 |
| --- | --- | --- |
| `today-fixture-light` | `today` | 逾期、今天待办和已完成 |
| `calendar-light` | `calendar` | 月历浅色、分类圆点、标题条、`+N` |
| `calendar-expanded` | `calendar` | 在月历内部展开 17 日任务 |
| `calendar-dark` | `calendar` | 月历深色 |
| `matrix-light` | `matrix` | 四象限及分类筛选 |
| `repeat-cross-month` | `calendar` | 周重复跨到 12 月的 5 次 occurrence |

每个名称同时提供无后缀原图和 `-390.png`。
