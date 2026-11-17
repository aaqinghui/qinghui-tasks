# HarmonyOS 分享文本与 JSON 备份

## 1. 范围

M11 补齐两条本地优先能力：

- 从其他应用通过系统 Share Kit 分享纯文本，打开快速录入并预填，不自动创建任务；
- 在「设置 → 数据与备份」通过系统文档选择器导出 Android 兼容 JSON，校验后合并恢复。

本波不包含 Form Kit、后台定时同步或服务器端备份接口。

## 2. 外部分享

`EntryAbility` 在 `onCreate` 和 `onNewWant` 中都检查
`ohos.want.action.sendData`。`module.json5` 按官方 Share Kit 接收方规范声明：

```json
{
  "actions": ["ohos.want.action.sendData"],
  "uris": [
    {
      "scheme": "file",
      "utd": "general.text",
      "maxFileSupported": 1
    }
  ]
}
```

`ShareLaunchIntents` 通过 `systemShare.getSharedData(want)` 读取第一条非空文本记录，
只把归一化后的标题和描述放入进程内待处理队列。分享原文不写日志、截图或测试夹具。

`ShareLaunchLogic` 是纯逻辑边界：

- 去除首尾空白；空文本给出中文错误并保留主页；
- 标题最多 300 个 UTF-16 单元，截断时不拆分代理对；
- 超长文本把完整原文放入可编辑描述，避免内容丢失；
- `http://` 或 `https://` 单条 URL 被识别为链接；短 URL 完整进入标题，
  超长 URL 完整进入描述；
- 分享队列与通知深链队列完全分离，不互相清除。

根页按“分享 → 通知深链”的顺序消费待处理启动意图。已有快速录入、任务编辑或
离开确认打开时不抢占当前弹层；关闭后再消费下一条，因此普通冷启动、通知深链和
分享深链不会覆盖彼此。分享只打开 `TaskQuickAddSheet`，保存仍需用户明确操作。

## 3. 备份格式

备份格式与 Android `TaskBackup` v1 对齐：

```text
format = qinghui.tasks.backup
version = 1
tasks[]
categories[]
projects[]       // project.tags 内嵌 ProjectTag
kanbanStatuses[] // 空数组，Android 会回退默认看板
projectFolders[] // 空数组，当前 Harmony 不管理文件夹
taskFilters[]
tags[]           // Harmony 扩展，保留标签 projectId，Android 忽略
```

任务字段包括：

- 标题、描述、日期、时间、结束日期/时间、URL；
- 优先级、完成、置顶、删除、父任务、看板状态；
- `checklistItemsJson`、`tagIdsJson`、`reminderTimesJson`、`repeatJson`；
- 项目、分类、版本、更新时间、同步版本和 revision。

`createdAt` 由 Harmony 任务更新时间推导为 ISO-8601；Android 可正常解码。
分类颜色/emoji、项目归档状态和筛选器条件保持 Android 字段名。筛选器中的“全部”
导出为 Android 使用的 `全部`，内部 `all` 在解码时归一化。

导出不包含会话 Token、密码、Authorization、S3 密钥或外部日历凭据。

导入边界：

- 文件最大 25 MB，最多 100000 条任务、1000 个分类/项目/筛选器、10000 个标签；
- 非法 JSON、错误格式/版本、字段类型错误、重复 ID、空 ID、空标题和超限立即失败；
- 顶层非必需集合缺失时使用空数组，旧备份缺少任务字段时使用默认值；
- Android 的 `taskFilters`、`project.tags` 和 Harmony 扩展 `tags` 均可读取。

## 4. 合并恢复

导入先完整解码并显示数量和确认对话框，用户确认后在一个 RDB 事务内执行：

1. 只插入本机不存在的任务、项目、分类、标签和筛选器 ID；
2. 已有 ID 全部跳过并分类计数，不更新本机标题、时间、完成状态或元数据；
3. 任务引用缺失项目/分类时回退到 `inbox` / `life`，删除未知标签引用和父任务引用；
4. 筛选器按导入后的项目、分类、标签重新校验悬空条件；
5. 导入任务设置 `dirty = 1`，服务器版本归零，冲突快照清空；
6. 导入筛选器设置本地 dirty，保留 tombstone；
7. 提交后发布一次任务变更事件，根页刷新任务/矩阵/日历/筛选器，提醒服务重排通知；
8. 导入本身不调用 HTTP 同步；下一次按现有 revision/push 规则处理 dirty 数据。

任一写入失败会回滚整个事务，本机数据保持不变。

## 5. 文档选择器

`BackupFileService` 使用 `picker.DocumentViewPicker`：

- 导出：`save()` 预填 `清辉清单备份-yyyyMMdd-HHmm.json`；
- 导入：`select()` 只接受单个 `.json`；
- 读取前通过文件描述符 `stat` 检查大小，再按授权 FD 读入 UTF-8，避免重复打开用户 URI；
- 取消返回取消状态，不修改本机数据；
- 打开、读取、写入或校验失败均显示可操作中文错误。

## 6. 验证

纯逻辑：

```bash
cd harmony
node scripts/check-gallery.mjs
./scripts/verify-behavior-vectors.sh
hvigorw test --mode module -p product=default \
  -p module=entry@default --no-daemon
```

M11 新增 Hypium 覆盖：分享文本/URL/超长/代理对，备份字段往返、旧字段默认值、
非法 JSON、类型错误、重复 ID、大小上限、只补缺失 ID、引用校正和敏感字段排除。

设备已走查：

- 设置页数据与备份入口、系统保存选择器、导出成功摘要；
- 合成备份校验确认、合并摘要、任务/分类/项目/标签/筛选器恢复；
- 同一备份重复导入时全部按已有 ID 跳过；
- 导入任务 `dirty=1`、服务器版本为 0，筛选器 dirty/tombstone 语义保留；
- 浅色 390×844 截图见 `evidence/m11/`。

## 7. 未完成与限制

- 模拟器没有可稳定自动化的系统分享来源，Share Kit 面板到清辉清单的端到端点击
  未在本轮设备环境中完成；分享归一化、启动队列和快速录入预填由 Hypium 覆盖，
  需要在有可分享文本应用的真机/模拟器手工验收。
- 深色 M11 截图未完成：设备随后进入锁屏，按收口要求停止继续探测。
- 系统文档选择器取消按钮未单独做设备点击；取消与关闭确认分支已实现，
  仍需随下一次手工验收补录。
- 当前模拟器仍不开放代理提醒，导入后提醒计划进入既有失败提示，不能据此宣称
  真实通知已触发。
- Harmony 不管理项目文件夹和看板状态，导出使用空集合或默认字段；导入时忽略这两类
  Android 兼容元数据。
