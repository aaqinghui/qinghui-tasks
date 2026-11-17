# M11 分享与备份证据

设备：HarmonyOS 模拟器 `127.0.0.1:15556`

逻辑视口：390×844（原始 1170×2532，density 3.0）

截图使用合成备份：

- `settings-data-backup-light*.png`：设置页数据与备份入口；
- `backup-export-success-light*.png`：系统保存选择器写入后的摘要；
- `backup-import-confirm-light*.png`：JSON 校验通过后的合并确认；
- `backup-import-summary-light*.png`：首次恢复摘要；
- `backup-restored-task-light*.png`：恢复后的任务、分类、标签和重复状态。

已完成：

- 导出 JSON 为 606 B，结构含 `format/version/exportedAt/tasks/categories/projects/
  kanbanStatuses/projectFolders/taskFilters/tags`；
- 敏感字段扫描未发现 token、password、authorization、secretAccessKey、
  sessionToken 或 cookie；
- 合成包恢复 1 条任务、1 个分类、1 个清单、1 个标签和 1 个筛选器；
- RDB 检查任务 `dirty=1`、`server_version=0`，筛选器 `dirty=1`；
- 重复导入摘要为 0 条补入，任务 1、分类 2、清单 2、标签 1、筛选器 1 均跳过。

未完成：

- 系统分享面板端到端点击；
- 深色截图；
- 系统文档选择器取消按钮的单独设备点击；
- 模拟器代理提醒真实触发。
