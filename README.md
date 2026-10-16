# 清辉清单

清辉清单是一个以 Android 原生体验为先的个人任务管理器。首版采用 Kotlin、Jetpack Compose 和 SQLite，导航和任务列表参考 TickTick 的常见使用流程，视觉、组件和资源由本项目独立实现。

## 首版能力

- 收件箱、今天、未来和项目清单视图；支持跨视图搜索，今天页支持周日期切换与系统日历选择，可按项目文件夹、项目、分类与标签筛选。可在手机端新建项目清单和分类，并与思源配置同步。任务支持父子关系，并同步思源 `parentId`。
- 任务可添加多条检查清单项目，逐项勾选与删除；清单进度显示在任务卡片上，重复任务的单次修改会保留在对应实例中。
- 支持按项目创建任务标签、给任务添加或移除标签，并在清单页筛选、搜索标签；标签 ID 与任务 `tagIds`、思源项目 `project.json.tags` 保持对应。
- 可新建、编辑任务、备注、优先级、开始与结束日期/时间、网页链接及完成状态；链接可从任务列表直接打开。
- 支持日、周、月、年重复规则，可设置间隔、每周日期和结束日期或次数；可单独编辑本次或整个系列，完成和跳过状态写入思源 `repeat.instances` 与 `excludeDates`。
- 支持删除任务；已同步任务会先在本机记录删除标记，成功同步后再从思源移除，避免任务重新出现。
- 任务保存在本机 SQLite 中；支持一个任务设置多个提醒时刻，Android 系统通知按每个时刻单独调度。
- 提醒通知可直接打开对应任务，提供快捷完成和延后 10 分钟；完成重复实例会同步写入对应实例状态。
- 在「思源同步」中填入思源服务器地址和 API Token，可双向同步插件的 `reminder.json`，并读取 `project.json`、`project_folders.json`、`categories.json`、`reminder-settings.json` 显示桌面项目层级、分类和全局/项目自定义看板状态；任务看板状态可在手机端设置。
- 可选配置 S3 兼容对象存储（AWS S3、MinIO 等），将任务和全部清单元数据同步到单个 JSON 对象。使用 SigV4、ETag `If-Match` 与首次创建 `If-None-Match: *` 防止并发覆盖；并发冲突会提示重试，不会静默覆盖。
- 可先只读测试思源连接，再开启自动同步；自动同步会在应用启动和手机任务变更时运行，也可手动同步并查看最近结果与失败原因。
- 写回前会保存最多 5 份本机远端快照；发现桌面与手机同时修改同一任务时保留两端版本，可在同步设置中选择保留手机版或采用思源版。
- 思源 API Token 和 S3 Secret Access Key 使用 Android Keystore 加密保存。远程服务器建议配置 HTTPS；本地 MinIO 可使用 HTTP。
- 可通过系统文件选择器导出或合并导入本地 JSON 备份；备份包含任务、分类、项目、文件夹、看板状态和思源同步状态，不保存服务器地址或 Token。导入只补入本机不存在的 ID。

## 构建

```bash
./gradlew assembleDebug
```

调试 APK 输出到 `app/build/outputs/apk/debug/app-debug.apk`。工程使用本机 Android SDK 的 `local.properties`，该文件不会提交到 Git。

## 数据与同步

- 本机任务保存在应用私有目录的 SQLite 数据库中。
- 思源连接设置用于访问 `siyuan-plugin-task-note-management` 的任务、项目、文件夹、分类和看板配置 JSON；同步保留 `repeat`、`reminderTimes` 等任务字段，任务文件使用 `/api/file/getFile` 与 `/api/file/putFile`。
- 检查清单以 `checklistItems` 数组写入思源任务 JSON，并包含在本地 JSON 备份和 S3 对象中；SQLite v9 会从已有思源同步快照迁移此字段。
- 任务标签以 `tagIds` 写入思源任务 JSON，项目标签元数据写入 `project.json.tags`，并随本地备份和 S3 对象同步；SQLite v10 会从已有思源同步快照迁移标签。
- 手机新建的项目追加到思源 `project.json`，新分类追加到 `categories.json`；同步保留桌面端已有项目字段和分类内容，手机新增项目只使用清辉清单生成的 ID。
- S3 同步在「思源同步 → 配置 S3 兼容存储同步」中设置 Endpoint、Bucket、对象路径、Region 和密钥。任务冲突以更新时间较新的一端为准；更新时间相同但内容不同时停止同步并提示，避免覆盖。同步使用单对象 JSON，适合个人设备间同步，不是多用户协作数据库。
- 原始滴答清单 APK 仅供本机静态分析，不属于应用资源或 Git 提交内容。
