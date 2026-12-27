# Flutter S3 同步实施记录

## WebDAV 功能分支的兼容更新

[三目标实施记录](WEBDAV_SYNC_PROGRESS.md)记载后续分支的行为。原客户端「HTTP 已登录时暂停 S3」的判断改为在同一数据集只激活一个明确确认的目标。旧服务端需先升级以核对身份。已有 S3 位置和旧版备份保留，普通任务、软删除和恢复仍可使用已有 v1 文件。

带最终清除的上传需要重新确认并停用旧设备。真实 S3 适配器使用 `K.sync/v2/devices/W.json`，在写入前保留对应的 `K.sync/v2/migrations/W/<sequence>-<hash>.json`，把旧设备文件和旧备份的摘要与新文件绑定。原 v1 文件保持只读。检测到旧端再次写入、证明文件缺失或内容不符时停止同步，保留原目录和本机数据。当前版本的迁移针对最终清除，任务标签仍沿用现有业务编码；同步完整性方案中独立规划的标签 ID、偏好与可选资料扩展尚未在本批发布。升级时须先备份，不可用旧客户端反向覆盖新文件。

本节之后各节为最初 S3 接入时的配置、格式和验证记录。

[产品与验收契约](S3_SYNC_PRD.md) · [验证记录](MIGRATION_STATUS.md) · [原始 COS 问题](https://github.com/aaqinghui/qinghui-tasks/issues/3)

第 1 至 5 节记录 v1 实现。第 6 节为[多厂商产品要求](S3_SYNC_PRD.md#13-多厂商接入与验收)及其实现边界。五家服务的实际验证状态以[实桶验收记录](SYNC_COMPLETENESS_IMPLEMENTATION.md#73-多厂商实桶验收)为准。

## 1. 配置

从“我的 → 同步与备份 → S3 兼容存储”进入。推荐使用专用私有桶、独立的最小权限密钥和桶版本控制。快照正文没有端到端加密。只有启用前台自动同步后，启动、回到前台和本地变更才会触发同步。

| 服务 | Endpoint 示例 | Bucket | Region | 寻址方式 |
| --- | --- | --- | --- | --- |
| 腾讯云 COS | `https://cos.ap-shanghai.myqcloud.com` | 桶名加连字符和 APPID | `ap-shanghai` | 自动或虚拟主机式 |
| AWS S3 | `https://s3.us-east-1.amazonaws.com` | 桶名 | `us-east-1` | 自动 |
| 阿里云 OSS | `https://s3.oss-cn-hangzhou.aliyuncs.com` | 桶名 | `cn-hangzhou` | 虚拟主机式 |
| 七牛云 Kodo | `https://s3.cn-east-1.qiniucs.com` | S3 空间名 | `cn-east-1` | 自动或路径式 |
| 自建 MinIO | `https://storage.example.org:9000` | 桶名 | 按实例设置 | 路径式 |
| 其他 S3 兼容存储 | 手动填写服务地址 | 桶名 | 按服务设置 | 自动或手动指定 |

预设可在 Region 右侧选择常用地域，也可输入地域 ID。路径式始终保留完整主机名和端口。旧版本若已把与桶同名的主机首段剥离后保存，无法凭现有记录推断原地址，请先核对并手动纠正地址，再重新输入该服务的密钥。

[腾讯云域名规则](https://cloud.tencent.com/document/product/436/96243)要求新桶使用虚拟主机式。已填写桶子域时不重复拼接。IP 和 localhost 自动选择路径式。只有显式勾选风险提示后，才允许回环和 RFC 1918 私网地址使用明文 HTTP。客户端不跳过证书校验，不自动跟随签名请求重定向。

测试连接仅列举设备前缀，不写入数据或保存草稿。正式同步需要 ListBucket、读取旧对象和所有设备快照的 GetObject、写本机快照的 PutObject。读取不到旧对象时只有确认为对象不存在才继续。403 应先检查权限，不能当成空桶。

## 2. 代码与存储边界

- `s3_wire.dart` 使用固定的 `aws_signature_v4 0.6.13` 和 `aws_common 0.7.16`。由签名器生成 S3 服务签名，现有 HTTP 客户端负责发送同一 URI 和正文，并在发送层禁止重定向。每次请求最多 60 秒，错误信息只取可识别的错误码。
- `s3_service.dart` 把单一配置、密钥、写入者 UUID、设备绑定 UUID、自动同步设置和上次成功时间作为一条系统安全记录原子替换。iOS 现有通道已用 ThisDeviceOnly。端点或 Region 变化时禁止复用密钥。来源指纹由规范化地址、Region、桶名和对象路径决定。设备绑定不符时更换写入身份，保留旧槽位及历史因果分量。
- `s3_controller.dart` 管理前台计时与状态。SQLite 业务表更新在提交后触发 5 秒防抖，自动同步之间至少 60 秒，手动操作可立即执行。应用离开前台时撤销定时器。HTTP 会话恢复优先，已认证时允许只读连接测试，登录绑定和同步写入必须等待当前 S3 操作结束。
- `s3_merge.dart`、`task_repository_s3.dart` 负责合并。SQLite v15 新增按来源隔离的 `s3_state` 和 `s3_decisions`。因果基线与待处理冲突分列保存，便于启动时单独读取冲突。多次解决同一实体会保留各自的决定。清除配置时删除这些本机记录，保留业务数据与云端文件。

## 3. 对象协议

以默认路径为例，旧对象 `qinghui/tasks.json` 只在首次迁移时读取，合法的 `qinghui.tasks.backup` v1 使用现有备份解码器，逐实体作为候选合并。失败会阻止本轮写入。新对象为 `qinghui/tasks.json.sync/devices/<writerId>.json`，每台设备只覆盖自己的对象。禁止新旧版本继续同时写入。

列举按 [ListObjectsV2](https://docs.aws.amazon.com/AmazonS3/latest/API/API_ListObjectsV2.html) 分页，忽略不匹配的文件名。每页最多 2 MiB，最多 100 页、64 个设备，单对象最多 25 MiB。未知协议、重复实体、无效摘要、错误来源和损坏列表都会停止本轮。

### 3.1 快照 JSON

```json
{
  "format": "qinghui.tasks.s3.sync",
  "version": 1,
  "sourceFingerprint": "<sha256>",
  "writerId": "<uuid>",
  "deviceBindingId": "<uuid>",
  "sequence": 12,
  "writtenAt": 1790000000000,
  "entities": [
    {
      "kind": "task",
      "id": "task-id",
      "vector": {
        "<writer-uuid>": 3,
        "<other-writer-uuid>": 2
      },
      "digest": "<payload 的 sha256>",
      "payload": {
        "...": "可移植业务字段"
      }
    }
  ]
}
```

字段约束：

- `format`/`version`：固定标识与协议版本。`version > 1` 直接失败。
- `sourceFingerprint`：与当前配置不一致则拒绝。
- `writerId`：必须等于槽位文件名中的 UUID。
- `deviceBindingId`：所有槽位都必须是合法 UUID；只有本机槽位（`writerId == 本地 writerId`）还要求与本机设备绑定值一致，不匹配表示备份复制/身份冲突，禁止覆盖该槽位。其他设备槽位按自己的 writer id 合并。
- `sequence`：writer 本地递增，仅作诊断与槽位新旧提示，不参与因果合并。
- `writtenAt`：仅显示，不参与胜负判断。
- `entities`：按 `(kind, id)` 排序；同快照不得重复。
- `vector`：非空正整数字典；键是 writer id 或只读迁移来源 `legacy`，值是各 writer 的因果计数。
- `digest`：对 `payload` 的规范 JSON 字节做 SHA-256。
- `payload`：不包含 HTTP 同步字段、S3 向量、`dirty`、服务器游标和本机路径。

实体 `kind` 固定为：

```text
task
category
project
projectFolder
taskFilter
tag
dayPlan
listTemplate
boardColumns
```

### 3.2 规范 JSON 与摘要

规范化函数 `canonical` 的约定：

- Map 键按 UTF-16 字典序排序；
- 不输出无意义空白和换行；
- 字符串转义规则固定；
- 数组顺序保留，禁止在语义集合刚好无序时依赖输入顺序；
- 摘要只覆盖 `payload`，不覆盖 `vector`、`sequence` 和 `writtenAt`。

这样同样的业务内容在不同设备编码出的摘要是稳定的。测试必须覆盖 Map 插入顺序不同但摘要相同的情况。

### 3.3 业务实体精确 schema

不能直接复用 `BackupService` 的 `_taskToBackup` 等导出形状作为同步协议。现有备份字段存在：

- 项目内嵌标签、项目文件夹缺 `version/updatedAt/deletedAt`；
- organizer 默认不含删除文档；
- 提醒 ID 在备份导入与 HTTP 导入中有两套生成规则；
- 任务 DTO 混有 HTTP 版本、dirty、冲突字段。

版本化编解码器 `s3_codec.dart`，只接受下表列出的字段。**同一 `version:1` 中出现未知字段或类型不符时整份快照失败，不能丢弃未知字段后继续合并；不兼容扩展必须提升协议版本。**

#### 通用规则

- JSON 必须使用对象；可空字段必须显式写 `null`，不允许用省略表示；
- 字符串 ID 非空；列表、Map 值的类型固定；
- 时间点用 UTC epoch 毫秒整数；本地日历日用 `YYYY-MM-DD`；墙上时间用自午夜起的分钟整数 `0..1439`；
- 对象 ID（任务、步骤、提醒、项目等）原样保留，导入旧备份时才由适配器生成确定性 ID；
- 无序集合按固定顺序编码：`labels` 按字符串排序；`checklistItems` 按 `(sortOrder, id)`；`reminders` 按 `(minuteOfDay, anchor, id)`；`completedOccurrences` 排序；
- 列表字段内部对象也递归按 Map 键字典序规范化；
- 每个实体摘要只对 `payload` 的规范 JSON 计算 SHA-256。

#### task payload

```json
{
  "id": "string",
  "title": "string",
  "note": "string",
  "projectId": "string",
  "categoryId": "string",
  "parentId": "string|null",
  "status": "open|completed|cancelled",
  "priority": "none|low|medium|high",
  "pinned": true,
  "dueDate": "YYYY-MM-DD|null",
  "dueTimeMinutes": null,
  "endDate": "YYYY-MM-DD|null",
  "endTimeMinutes": null,
  "deadlineDate": "YYYY-MM-DD|null",
  "timezone": "IANA timezone id",
  "sortOrder": 0,
  "kanbanColumnId": "string",
  "repeatKind": "none|daily|weekly|monthly|yearly|yearly_lunar|custom|ebbinghaus",
  "repeatInterval": 1,
  "repeatUntil": "YYYY-MM-DD|null",
  "repeatConfig": {},
  "completedOccurrences": ["YYYY-MM-DD"],
  "createdAt": 0,
  "updatedAt": 0,
  "completedAt": null,
  "deletedAt": null,
  "purgedAt": null,
  "labels": ["tag name"],
  "checklistItems": [
    {"id": "string", "title": "string", "completed": false, "sortOrder": 0}
  ],
  "reminders": [
    {"id": "string", "minuteOfDay": 0, "anchor": "scheduled"}
  ],
  "url": "string"
}
```

`dueTimeMinutes`、`endTimeMinutes`、`completedAt`、`deletedAt`、`purgedAt` 允许 `null`；`repeatConfig` 是当前持久化配置的规范 JSON，不再重算其键值。`Task.version`、`dirty` 和 HTTP 字段不在 payload 中。

#### metadata payload

| `kind` | 精确字段（除可空标注外都必填） |
| --- | --- |
| `category` | `id`、`name`、`color`、`icon`、`sortOrder`、`updatedAt`、`deletedAt: int|null` |
| `project` | `id`、`name`、`color`、`icon`、`sortOrder`、`archived`、`folderId`、`updatedAt` |
| `projectFolder` | 活实体：`id`、`name`、`parentId`、`icon`、`sortOrder`、`collapsed`、`updatedAt`；墓碑：`id`、`deleted: true`、`deletedAt` |
| `taskFilter` | `id`、`name`、`criteria: {projectId,categoryId,tagId,priority,dateScope,includeCompleted}`、`updatedAt`、`deleted` |
| `tag` | `id`、`projectId`、`name`、`color`、`updatedAt`、`deleted` |
| `dayPlan` / `listTemplate` / `boardColumns` | `id`、`data: object`、`updatedAt`、`deleted` |

`TaskCategory.version`、`TaskProject.version`、`TaskProject.dirty/folderDirty`、`TaskTag.version`、`SavedTaskFilter.version`、`OrganizerDocument.version/dirty`、`Task.occurrenceRevisions`（本机撤销/版本缓存）和 `Task.definitionBaseKey`（重复投影瞬时键）均不进入 payload；它们是其他通道或界面缓存字段，S3 因果版本只由 envelope 的 `vector` 表达。

本地快照构建器必须使用带删除项的读取路径：分类/筛选器/标签/organizer 明确传 `includeDeleted: true`，任务读取所有未物理清除的行；不能调用备份默认过滤后的列表，否则墓碑会消失。

#### 墓碑和删除状态

- `isTombstone(kind,payload)` 固定定义：任务/分类看 `deletedAt != null`（彻底删除另外有 `purgedAt`）；项目文件夹看 `deleted == true`；筛选器、标签、organizer 看 `deleted == true`。项目没有 S3 墓碑，只有 `archived`。
- 任务、分类保存 `deletedAt`/`purgedAt`（null 表示未删除）；项目只保存 `archived`，不保存删除墓碑；
- 筛选器、标签、organizer 文档保存 `deleted`；
- 项目文件夹在本机是物理删除，S3 状态表必须保留最后一次 payload，发现本地行消失时生成 `{"id":..., "deleted":true, "deletedAt":...}` 墓碑并增加当前 writer 向量；
- 本地同步状态保存每实体最新 payload（见第 7 节），因此物理删除后仍可重建墓碑和旧标题。

## 4. 同步与恢复

1. 记录下载前存在的文件夹 ID。其他业务实体在 SQLite 中保留删除状态。下载并验证所有槽位后，用独立 isolate 打开同一路径的 SQLite 连接，在一个立即事务中读取最新业务数据、合并、更新 HTTP 待发送记录并冻结上传内容。内存数据库测试使用原连接。网络请求不占用事务。
2. 对照上次本机快照，内容变化时递增本机向量分量。消失的文件夹生成一次墓碑，已有墓碑不再递增。相同摘要合并向量，严格支配才允许自动覆盖。并发修改保留本机和远端候选，已有冲突保持锁定。明确选择版本后生成支配各候选的新向量。采用远端前复核本机摘要，避免覆盖新编辑。
3. 校验父任务和文件夹环，隔离不安全的变更。文件夹删除后解除清单和直接子文件夹的归属。分类删除后引用方回退到可用的默认分类，标签删除后清理对应清单中的旧名称，保留后来新建的同名标签。派生修改合并引用方的因果信息。
4. 同一事务内更新业务行、关系、冲突和基线，重新编码核对摘要。HTTP 未解决冲突锁定对应实体，已有待发送数据替换成当前内容，遇到在途写入则回滚。此分支以当前主线 HTTP 契约为准，S3 文件夹不改动 Go 协议。
5. PUT 前比较云端本机槽位的摘要和向量，无变化时不写。上传失败仍保留已提交的业务结果，下次重新比较实际槽位。上传期间的新编辑仍会与冻结基线不同。
6. 移除设备需额外 DeleteObject 权限。只允许删除明确确认的其他设备快照。再次读取目标与本机槽位，目标有未合并的数据或序号已变化时拒绝删除。先停用旧设备同步，避免检查和删除之间的并发更新。

## 5. 复验

运行 `flutter test test/s3_provider_test.dart test/s3_sync_test.dart test/s3_transport_test.dart test/settings_navigation_test.dart test/sync_controller_test.dart`、`dart analyze lib` 和 `./scripts/check.sh`。回环 HTTP 服务独立校验实际请求的 SigV4、正文摘要、非默认端口和中文路径。六种配置使用模拟对象服务和两份文件 SQLite 验证重启与双向结果。实桶需另用非生产凭据和隔离前缀验证，真机需检查安全存储、生命周期、网络权限和长列表性能。

## 6. 多厂商传输方案

共用 `S3Config`、`S3Wire`、`S3Service` 和现有合并算法。服务商预设只生成配置和必要的校验。沿用现有 SigV4 签名器、HTTPS 策略和设备快照，不引入各家原生 SDK。按[多厂商验收矩阵](SYNC_COMPLETENESS_IMPLEMENTATION.md#73-多厂商实桶验收)核对结果。

### 6.1 设置与签名（S3-P2-3、S3-P1-2）

在 `s3_page.dart` 的连接信息顶部加服务商选择。Region 变化时只更新自动生成的地址。旧配置缺少服务商时按原值打开，未识别的地址走自定义。预设名只保存在本机配置，不参与来源指纹，不发送给 HTTP、S3 或个人备份。切换服务后清空草稿密钥，沿用现有凭据绑定检查，地址或签名地域变化必须重填。

| 服务 | 配置与测试样例 | 需要核对的差异 |
| --- | --- | --- |
| [AWS S3](https://docs.aws.amazon.com/general/latest/gr/s3.html) | `us-east-1` → `s3.us-east-1.amazonaws.com` | 按区域生成端点。中国区域使用对应的 `amazonaws.com.cn` 域名。通用桶名含点时可用支持的路径式，保留证书校验 |
| [腾讯云 COS](https://cloud.tencent.com/document/product/436/41284) | `ap-shanghai` → `cos.ap-shanghai.myqcloud.com` | Bucket 填完整名称含 APPID。新预设使用桶子域，旧桶已存路径式不自动改写 |
| [阿里云 OSS](https://help.aliyun.com/zh/oss/developer-reference/use-aws-sdks-to-access-oss) | `cn-hangzhou` → `s3.oss-cn-hangzhou.aliyuncs.com` | [仅允许虚拟主机式](https://help.aliyun.com/zh/oss/developer-reference/compatibility-with-amazon-s3)。使用地域 ID 和服务名 `s3` 签名，不套原生 OSS 签名 |
| [七牛云 Kodo](https://developer.qiniu.com/kodo/4088/s3-access-domainname) | `cn-east-1` → `s3.cn-east-1.qiniucs.com` | 填空间概览的 S3 空间名。支持两种寻址和 [V4 签名](https://developer.qiniu.com/kodo/4093/s3-authentication)。[列举](https://developer.qiniu.com/kodo/4087/compatible-s3-api)不要求 encoding-type |
| MinIO / 其他 | 保留用户提供的主机、端口及地域 | MinIO 预设默认路径式。自定义沿用第 1 节规则，已知 OSS 端点仍限制寻址 |

OSS 响应若明确含 [0002-00000033](https://help.aliyun.com/zh/oss/user-guide/0002-00000033)，提示确认该服务是否开启 S3 V4。签名不匹配提示核对地域、地址与密钥。普通 403 只提示检查对应操作权限。只展示预定义提示，不打印响应正文或签名，不退回 V2 签名。

### 6.2 列举（S3-P1-3）

保留 `S3Wire.list` 的前缀过滤、页数和设备数上限。V2 按 `IsTruncated` 和 `NextContinuationToken` 继续，游标原样作为参数交给签名器编码。截断却没有有效下一页、游标重复或某页失败时，丢弃本轮未完成列表，提示分页失败，不合并、不上传。

用隔离前缀和小分页实测。仅在目标服务确认不支持 [ListObjectsV2](https://docs.aws.amazon.com/AmazonS3/latest/API/API_ListObjectsV2.html) 时增加旧版列举。此时从第一页按同一前缀重新列举，使用 `marker` 和 `NextMarker`，无分隔符且省略 NextMarker 时取本页最后一个原始 Key。游标必须前进，禁止拼接两种协议的分页结果。403、超时、坏 XML 或第二页失败不触发协议切换。没有此需求时不增加回退请求。

### 6.3 只读测试与正式同步（S3-P1-4）

- `S3Service.test` 只列举，提示“可列举设备快照”，不写配置或探测对象。空桶可通过。
- 正式同步走现有列表、读取、合并、写本机槽位流程。首次实际 PUT 后 GET 同一对象，对比本次上传的原始字节摘要。已完成的回读可直接复用。普通无变化同步不写对象，无需 DELETE 权限。设备移除仍单独确认和授权。
- 读取失败不当空桶。写入被拒提示缺写权限。PUT 响应丢失或回读失败时提示“上传结果待确认”，不更新最近成功时间，保留已落库的修改。重试先读本机槽位，按现有摘要和向量比对，已一致时不重复上传。结果不一致时重新合并，保留冲突。快照 v2 复用已有迁移清单校验，不重复请求。
- 最小授权覆盖同步前缀的列举、旧对象和设备快照的读取、本机槽位的写入。使用快照 v2 时还须读取其他设备的迁移清单并写自己的清单。权限随启用的数据分组扩展。

### 6.4 对象键与来源（S3-P2-1、S3-P2-2）

已识别的 [COS](https://cloud.tencent.com/document/api/436/13324) 和 [OSS](https://help.aliyun.com/zh/oss/user-guide/0016-00000003) 区域地址分别按 850 和 1023 字节校验完整键。v1 的设备后缀占用 55 字节。兼容接口的边界仍需实桶复核。

首次接入和切换 S3 位置时，先读取目标设备快照和适用的旧备份，显示本机、远端、删除和内容差异数量。用户确认后重新读取并对比，任一侧有变化则要求重新确认。直接合并第二次核对的内容。旧位置未解决的冲突会阻止切换，取消保留原配置。这里仅涉及 S3 位置，HTTP 跨通道授权及快照 v2 迁移另见同步完整性方案。

`S3Config` 对规范化对象键按 UTF-8 原始字节计数，含目录和后缀，不含域名、桶名和 URL 转义膨胀。共用实际构造键的函数，按当前启用协议中最长的写入键校验。AWS [上限 1024 字节](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-keys.html)。七牛[上传说明](https://developer.qiniu.com/products/kodo/development-guidelines/upload-types)列出 750 字节，须实测 S3 接口边界，不能直接认定与原生接口相同。其他服务按已确认的限制处理，未知时沿用 S3 基线并提示服务端明确返回的超限错误。

示例：K 长 960 字节时，v1 设备键长 1015 字节。快照 v2 迁移清单含 36 字符 UUID、十进制序号与 64 位十六进制摘要，序号为 1 时已达 1088 字节。按最多 19 位正整数预留 146 字节后缀，1024 字节上限下 K 最长 878 字节。仅在启用对应格式时应用该限制。现有配置仍可载入和读取，升级前先检查，过长则保留旧数据并提示缩短路径后按切换流程确认，不截断或自动换桶。

沿用 v1 来源算法，规范化协议、域名、默认端口和单个桶子域；Region、桶和键参与比较。预设与自定义输入相同位置时指纹相同。区域地址、双栈地址和自有别名不自动互信。读取到有效快照且来源指纹不同，在 `s3_service.dart` 单独提示核对另一端的连接设置，不把该错误吞并为格式损坏。切换位置按[目的地授权规则](SYNC_COMPLETENESS_IMPLEMENTATION.md#41-所有写入入口共用目的地授权p1-4)先只读核对，再确认和保存。
