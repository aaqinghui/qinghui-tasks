# M11 分享与备份证据

设备：HarmonyOS 模拟器 `127.0.0.1:15556`

逻辑视口：390×844（原始 1170×2532，density 3.0）

补充分享返工验收设备：`127.0.0.1:5555`，逻辑视口 440×744
（原始 1320×2232，dark）。

截图使用合成备份：

- `settings-data-backup-light*.png`：设置页数据与备份入口；
- `backup-export-success-light*.png`：系统保存选择器写入后的摘要；
- `backup-import-confirm-light*.png`：JSON 校验通过后的合并确认；
- `backup-import-summary-light*.png`：首次恢复摘要；
- `backup-restored-task-light*.png`：恢复后的任务、分类、标签和重复状态。
- `share/share-panel-*-dark*.png`：系统“全部分享方式”中的清辉清单入口；
- `share/share-quick-add-*-dark*.png`：文本和链接分享后的快速录入预填；
- `share/share-saved-task-dark*.png`：用户保存后新增任务。

已完成：

- 导出 JSON 为 606 B，结构含 `format/version/exportedAt/tasks/categories/projects/
  kanbanStatuses/projectFolders/taskFilters/tags`；
- 敏感字段扫描未发现 token、password、authorization、secretAccessKey、
  sessionToken 或 cookie；
- 合成包恢复 1 条任务、1 个分类、1 个清单、1 个标签和 1 个筛选器；
- RDB 检查任务 `dirty=1`、`server_version=0`，筛选器 `dirty=1`；
- 重复导入摘要为 0 条补入，任务 1、分类 2、清单 2、标签 1、筛选器 1 均跳过。
- 系统分享面板实测出现“清辉清单”，点击后文本与链接均打开快速录入并预填；
- 文本分享保存前数据库无新任务，保存后新增 1 条；链接分享取消后未创建任务；
- 普通冷启动与通知任务深链无回归；
- 分享细节和 HAP 摘要见 `share/verification.json`。

未完成：

- 系统文档选择器取消按钮的单独设备点击；
- 备份页深色截图；
- 模拟器代理提醒真实触发；
- 其他应用富 HTML 分享记录的抽样验收。
