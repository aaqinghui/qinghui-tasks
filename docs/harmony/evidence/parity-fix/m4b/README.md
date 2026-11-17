# M4b 视觉一致性证据

## 设备与视口

- 目标：`127.0.0.1:15556`
- 原图：`1170 × 2532`
- density：`480`（3.0×）
- 逻辑视口：`390 × 844vp`
- 归一化图：`390 × 844`

## 路径

| 文件 | 内容 |
| --- | --- |
| `gallery-light-top/middle/bottom/end` | 浅色 Gallery 组件目录分段 |
| `gallery-dark-top/middle/bottom/end` | 深色 Gallery 组件目录分段 |
| `gallery-light-font200-top` | 200% 字体 Gallery |
| `today-light/dark` | 今天区段卡、页头、分类 tint badge |
| `today-light-font200` | 200% 字体今天页 |
| `quick-add-light/dark` | 快速录入解析 chips |
| `quick-add-light-font200` | 200% 字体快速录入，保存按钮可见 |
| `editor-light/dark` | 编辑器 Sheet 与字段 |
| `editor-light-font200` | 200% 字体编辑器 |
| `today-empty-light/dark` | today 语义图标空态 |
| `today-empty-light-font200` | 200% 字体 today 空态 |
| `inbox-empty-light/dark` | 收集箱语义图标空态 |
| `inbox-empty-light-font200` | 200% 字体收集箱空态 |

每个名称同时提供无后缀原图和 `-390.png` 归一化图。

共享图标总览位于 `../icons/`，详见该目录 README。

## 复现

```bash
cd harmony
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/capture-m4b-evidence.py
```

脚本会切换到系统字体滑块 3（标准）和 5（约 200%），完成后恢复标准。
