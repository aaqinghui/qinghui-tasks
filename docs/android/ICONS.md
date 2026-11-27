# Android 图标源与 QhIcon

更新时间：2026-11-28

## 1. 单一来源

- 三端 SVG 源：`design/icons/`。
- 元数据：`design/icons/icons.json`。
- 来源与许可：`design/icons/README.md`、`design/icons/LICENSE-APACHE-2.0`。
- Android 语义入口：`app/src/main/java/com/qinghui/tasks/design/QhIcons.kt`。
- 渲染入口：`app/src/main/java/com/qinghui/tasks/design/QhIcon.kt`。

Material Symbols Rounded 400（Apache-2.0）只作为临时来源和语义参考；清辉 SVG
统一为 24×24、2px 描边、圆端点和圆角连接。禁止使用滴答清单图标或截图。

## 2. 已导出 SVG

共 49 个语义图标：

| 语义名 | 文件 | 用途 | 替代 Material |
| --- | --- | --- | --- |
| `menu` | `svg/menu.svg` | 主导航抽屉 | `menu` |
| `search` | `svg/search.svg` | 搜索 | `search` |
| `more_vertical` | `svg/more_vertical.svg` | 更多操作 | `more_vert` |
| `arrow_back` | `svg/arrow_back.svg` | 返回 | `arrow_back` |
| `close` | `svg/close.svg` | 关闭、清空 | `close` |
| `add` | `svg/add.svg` | 新建 | `add` |
| `check` | `svg/check.svg` | 完成、选中 | `check` |
| `calendar` | `svg/calendar.svg` | 日历、日期 | `calendar_month` |
| `inbox` | `svg/inbox.svg` | 收集箱 | `inbox` |
| `list` | `svg/list.svg` | 任务列表 | `list` / `checklist` |
| `checklist` | `svg/checklist.svg` | 检查清单 | `checklist` |
| `tag` | `svg/tag.svg` | 标签、分类 | `label` / `sell` |
| `settings` | `svg/settings.svg` | 设置 | `settings` |
| `filter` | `svg/filter.svg` | 筛选 | `filter_alt` |
| `sort` | `svg/sort.svg` | 排序 | `sort` |
| `repeat` | `svg/repeat.svg` | 重复规则 | `repeat` |
| `reminder` | `svg/reminder.svg` | 提醒 | `notifications` |
| `pin` | `svg/pin.svg` | 置顶 | `push_pin` |
| `link` | `svg/link.svg` | 任务链接 | `link` |
| `matrix` | `svg/matrix.svg` | 矩阵 | `grid_view` |
| `arrow_up` | `svg/arrow_up.svg` | 上移、展开 | `arrow_upward` |
| `arrow_down` | `svg/arrow_down.svg` | 下移、收起 | `arrow_downward` |
| `event_note` | `svg/event_note.svg` | 未来 7 天 | `event_note` |
| `time` | `svg/time.svg` | 时间和提醒 | `access_time` |
| `completed` | `svg/completed.svg` | 已完成 | `check_circle` |
| `chevron_left` | `svg/chevron_left.svg` | 上一时间段 | `chevron_left` |
| `chevron_right` | `svg/chevron_right.svg` | 下一时间段 | `chevron_right` |
| `cloud_sync` | `svg/cloud_sync.svg` | 同步 | `cloud_sync` |
| `dark_mode` | `svg/dark_mode.svg` | 深色主题 | `dark_mode` |
| `delete` | `svg/delete.svg` | 删除 | `delete_outline` |
| `edit` | `svg/edit.svg` | 编辑 | `edit` |
| `flag` | `svg/flag.svg` | 优先级 | `flag` |
| `folder_open` | `svg/folder_open.svg` | 清单 | `folder_open` |
| `info` | `svg/info.svg` | 关于 | `info` |
| `visibility` | `svg/visibility.svg` | 密码和令牌显示 | `visibility` |
| `visibility_off` | `svg/visibility_off.svg` | 密码和令牌隐藏 | `visibility_off` |
| `chevron_down` | `svg/chevron_down.svg` | 展开 | `keyboard_arrow_down` |
| `chevron_up` | `svg/chevron_up.svg` | 收起 | `keyboard_arrow_up` |
| `light_mode` | `svg/light_mode.svg` | 浅色主题 | `light_mode` |
| `palette` | `svg/palette.svg` | 品牌配色 | `palette` |
| `refresh` | `svg/refresh.svg` | 刷新 | `refresh` |
| `remove` | `svg/remove.svg` | 减号、半选 | `remove` |
| `settings_suggest` | `svg/settings_suggest.svg` | 推荐设置 | `settings_suggest` |
| `skip_next` | `svg/skip_next.svg` | 跳过本次 | `skip_next` |
| `system_update` | `svg/system_update.svg` | 版本信息 | `system_update` |
| `task_alt` | `svg/task_alt.svg` | 任务完成 | `task_alt` |
| `today` | `svg/today.svg` | 今天 | `today` |
| `tune` | `svg/tune.svg` | 高级设置 | `tune` |

预览：`docs/android/evidence/icons/qh-icons-overview.png`。

## 3. 临时 Material 映射

临时 Material 映射已清零。`QhIcons.kt` 不再导入 Material Icons，所有语义
图标均从 `design/icons/svg/` 的路径数据构建。

## 4. Android 渲染规则

- 页面和 `Qh*` 组件只引用 `QhIcons.*`，再调用 `QhIcon`。
- `QhIcon` 默认 24dp，可传 16 / 20 / 24 / 28dp。
- tint 默认继承 `LocalContentColor`，页面可显式传语义色。
- `contentDescription` 必填；纯装饰图标传 `null`。
- 图标是 `ImageVector`，不随字体缩放比例拉伸。
- 点击图标使用 `QhIconButton`，保证 48×48dp 触控区。

## 5. 平台导出

### HarmonyOS

- 直接把 `design/icons/svg/` 资源放入 `resources/base/media/`。
- 使用 `Image($r('app.media.qh_icon_menu'))`，颜色通过 `fillColor`/tint 控制。
- 尺寸按 `16/20/24/28vp` 使用，不按 `fp` 缩放。

### iOS

- 生成 template image asset catalog，保留 PDF/SVG 单色模板。
- 使用 `.renderingMode(.template)` 和 `.foregroundStyle` tint。

### Android

- `QhIcons.kt` 使用与 SVG 相同的路径数据构建 `ImageVector`。
- `QhIcon` 只维护尺寸、tint、contentDescription 和 Material3 Icon 底层绘制。

## 6. 审计

```bash
tools/qh_usage_audit.sh
```

当前：

- 页面层直接 Material Icons 导入：`0`。
- QhIcon 内部临时 Material 映射：`0`。
- 已导出统一 SVG：`49`。
- 页面层直接 Material3 `Icon` 导入：`0`。

两类图标欠账分开统计，不会把内部临时映射伪装成已清零。
