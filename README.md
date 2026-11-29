# 清辉清单

清辉清单是一个以 Android 原生体验为先、支持多用户的私有任务与日程应用。Android 使用 Kotlin、Jetpack Compose 和 SQLite；Go 后端负责账号、工作区隔离、多端同步、外部日历连接器与 Agent 写入；思源与 S3 保留为兼容同步/备份路线。页面结构参考成熟待办产品的常见流程，视觉、组件和资源均由本项目独立实现。

服务端与双端同步的当前范围、协议和验收见[同步系统集成与收口](docs/SYNC_INTEGRATION.md)。

`main` 是唯一主干和发布来源，Android、HarmonyOS、共享设计与文档在同一条仓库历史中维护。新功能从 `main` 签出短分支，完成后合回 `main`；流程见 [docs/BRANCHING.md](docs/BRANCHING.md)。

做双端功能前先读[体验一致性](docs/EXPERIENCE_CONSISTENCY.md)：交付的是同一个用户在两端经历的同一件事，不是两端各有一个同名功能。先写共同体验，再写两端实现。

安卓打开已有任务时先显示阅读面板。在把手或正文上拖，面板跟着手指展开。点长描述靠下的一行，正文随键盘升起把那一行留在工具栏上方。侧栏选中的日程视图就是当前主页。从「生活」打开「最近删除」，返回时回到「生活」，再返回到手机桌面。移除后台后重开仍显示「生活」。今天、未来 7 天、收集箱、所有任务、清单和保存的筛选器遵循同样的规则。

从「设置」或「我的」打开外观、底栏页面、月视图显示、已完成任务、外部日历订阅时，两页会一起移动。顶栏和系统返回沿原路退回，在支持返回进度的设备上可从边缘拖动并撤回。[设置页转场](docs/DESIGN.md#navigation-motion)

可以在「侧栏 → 管理 → 筛选器」统一管理系统与自定义筛选器。自定义筛选器可在结果页改名或修改条件，保存后继续查看这组任务。在「我的 → 外观」点选显示模式、字号和品牌色即可生效。已有 v2 主题可以先预览再应用。鸿蒙版可以从月历或日历搜索打开同一条外部日程，关闭后继续原来的操作。[两端试用包与验证记录](docs/DELIVERY.md)

月视图沿用圆形选中日与淡周线。任务编辑与快速录入共用待办和日期时间面板。在任务、日历或矩阵里搜索时，切换「当前范围 / 全部清单」会在原页更新结果。安排今天按清单挑选任务。新增或修改页面时参照[文案与控件的项目规范](docs/DESIGN.md#ui-copy-and-interaction)和[安卓逐页设计方案](docs/DESIGN.md#android-ui-review-144)。
早期交互重构的设计取舍与验收记录见 [docs/INTERACTION_REDESIGN.md](docs/INTERACTION_REDESIGN.md)。
新增功能从[新页面设计与组件选用指南](docs/UI_BUILD_GUIDE.md)开工，可按动作查安卓和鸿蒙的组件、判断何时补库，并复制开工单。[手册第 6 页](design/ui-guide.html#p6)用一个地点簿演示组装过程，第 10 页展示子页返回与手势取消。[十页 PDF](design/清辉清单界面设计手册.pdf)
已有功能按需查阅[交互组合](design/parity/ANATOMY.md#shared-flows)、[平台差异与复盘](docs/UI_REVIEW_2026-11-26.md)及[全局布局交互稿](design/layout-preview-v2.html)。
常规交付验证本批功能。需求方明确发起性能专项时，测量范围和历史基线见[性能说明](docs/PERFORMANCE.md)。
HarmonyOS NEXT 客户端位于 `harmony/`，使用 Stage 模型、ArkTS、ArkUI 和状态管理 V2；
技术栈、组件与后续接口说明见 [docs/HARMONYOS.md](docs/HARMONYOS.md)。
Android、iOS、HarmonyOS 的共享设计令牌与自有组件契约见
[docs/CROSS_PLATFORM_UI.md](docs/CROSS_PLATFORM_UI.md) 和 [design/tokens.json](design/tokens.json)。

## 首版能力

双端继续开发的公共交互、接线检查和设备对照见[双端界面基础](docs/UI_FOUNDATION.md)。

- 收件箱、今天、未来 7 天和项目清单视图。任务搜索支持输入完整标题或连续几个字。选「当前范围」可按原视图及筛选条件查找。今天页集中展示今天与逾期任务并可一键顺延。侧栏显示收集箱、今天、未来和清单的未完成数量，并提供分类快捷卡片。项目、分类与标签可在手机端新建、重命名和筛选；项目支持归档与恢复，归档保留任务。项目文件夹目前只作为思源/S3 兼容元数据读取，不作为手机端管理入口。分类支持新建、重命名和调色。任务支持父子关系，并同步思源 `parentId`。
- 清单名称、颜色和归档状态通过清辉服务器同步；标签删除使用 tombstone，不会在另一台设备复活。Android 与 HarmonyOS 的 JSON 备份/S3 都读写同一份 organizer 数据。
- 收集箱与清单支持按日期、优先级、创建时间或标题排序，并记住上次选择。
- 安卓底部主导航包含任务、矩阵、日历和我的。已访问主分区保留 Compose 组合，未选择页面不放置、不绘制也不接收点击，主 Tab 不再对整页内容播放过渡或重复创建页面。各主分区分别保留滚动位置，返回后不会跳回顶部。矩阵按紧急度与重要性分成四个独立滚动象限，任务使用左对齐、带底色和左侧色条的独立卡片，整卡点击查看或编辑，矩阵内不提供勾选完成。日历提供列表、年、月、周、3日和日视图。月视图有两种显示方式：“日程月历”让整个区域显示月历和当天任务标题，点日期后压缩周行并在月历内部展开当天任务卡；“简约月历”保留日期分类圆点和下方当天列表。周视图可切换网格与按日期列表。日历会显示跨日期任务，时间网格空档可直接带入日期与时间创建任务；时间轴包含今天时会高亮当前时间并自动滚动到附近。
- 「我的」和「设置」下的外观支持浅色、深色、跟随系统、四套清辉品牌配色、Android 12+ 动态取色，以及紧凑、标准、大号应用字号。设计约定为页面、输入和弹层提供一致的中性底色，用品牌色标识选中状态与主要操作。底栏页面可显示、隐藏和排序，只剩一个页面时自动收起底栏，隐藏页面仍可从侧栏作为二级页面进入。
- 已完成任务支持“展开、折叠、隐藏”三种策略，也可从侧栏进入独立归档页。隐藏只影响任务与日历列表，不删除数据；已完成、取消完成和归档恢复仍参与本地通知与同步。
- 日历和矩阵可多选分类来源，并按清单、标签继续筛选；筛选状态会保留。两种月历都支持跟手翻月：拖动时前后月份随手指进入，松手按距离和速度吸附，每次滑动最多前进或后退一个月；日期条、三日/周/日时间轴同样支持页面内横滑。主 Tab 只响应底栏点击，避免两类横滑争夺同一手势。
- 新安装首次打开默认进入“今天”，后续重新启动会恢复上次使用的页面。
- 主加号、桌面快捷方式和应用「新任务」入口打开任务编辑页的创建态，复用编辑页的标题、描述、清单、优先级、日期、提醒和待办布局；标题与描述输入时面板紧贴 IME。在今天视图自动使用当前日期，在项目视图自动加入当前清单。
- 从其他应用分享文字时仍进入快速捕获面板，可识别常用中文日期和时间（如“明天”“今晚8点”“下周一”“月底”“10月20日”“下午3点”“14:30”），支持 `#标签`、`@清单`、`!高/!p1` 和“提前30分钟”。
- 任务页筛选收成一行；可按清单、分类、标签、优先级和日期组合，并保存为可横滑访问的自定义筛选器。
- 自定义筛选器会随手动备份、S3、清辉服务器和思源同步；删除使用 tombstone，避免另一台设备把筛选器复活。
- 提供桌面「清辉快速添加」小组件，点击后打开任务编辑页的创建态。
- 提供「清辉今日」桌面小组件，左上显示日期，右上只有一个加号，正文列表展示今天/逾期与未来 7 天回退任务，可打开任务、快速新增或在桌面勾选完成。
- 提供「清辉周历」桌面小组件，按今天起连续五天分列展示日程；点击任务、日期、空白区和右下加号分别进入任务、日视图、周视图和快速新增。
- 桌面卡片的共同体验、尺寸映射和验收路径见[桌面小组件](docs/DESKTOP_WIDGETS.md)。
- 长按应用图标可选择「新任务」快捷入口，直接打开任务编辑页的创建态。
- 支持从其他应用分享文字或使用“处理文字”发送到清辉，预填快速捕获面板的标题和描述。
- 重新打开应用时恢复上次主页面、日期、日历模式与清单/分类/标签筛选；已删除或同步消失的筛选项会自动回到“全部”。
- 任务可添加多条检查清单项目，逐项勾选与删除；清单进度显示在任务卡片上，重复任务的单次修改会保留在对应实例中。
- 支持按项目创建任务标签、给任务添加或移除标签，并在清单页筛选、搜索标签；标签 ID 与任务 `tagIds`、思源项目 `project.json.tags` 保持对应。
- 分类支持自定义名称、颜色和内置图标；图标面板按工作、学习、生活、健康、财务等分组，新增和编辑分类都可选择或清除图标，并继续以 Unicode emoji 随备份、思源和 HTTP 同步。
- 可新建、编辑任务标题、描述、清单、分类、日期、时间、提醒和重复规则；重复入口与日期、时间并列，常用日/周/月/年规则不再折叠在“更多设置”中。检查清单、网页链接、上级任务、标签、优先级、看板和结束时间仍收进高级设置。网页链接可从任务列表直接打开。
- 支持日、周、月、年重复规则，可设置间隔、每周日期、每月日期和结束日期或次数；重复任务按查询日期动态投影，不预生成未来数百条任务，可单独编辑、完成或跳过本次，状态写入 `repeat.instances` 与 `excludeDates`。
- 任务行支持长按快捷操作：置顶/取消置顶、编辑、跳过本次（重复任务）和删除；重复实例可另行选择删除整个系列，删除仍保留二次确认。
- 支持删除任务；已同步任务会先在本机记录删除标记，成功同步后再从思源移除，避免任务重新出现。
- 任务保存在本机 SQLite 中；支持一个任务设置多个提醒时刻，Android 系统通知按每个时刻单独调度。
- 提醒通知使用清辉通知图标，标题直接显示任务名，并提供“完成”和“延后 10 分钟”动作；完成重复实例会同步写入对应实例状态。
- 通知使用高重要性提醒频道，支持精确闹钟、重启/时区/时间变化/应用升级后重新调度；通知“完成”会立即更新本地并触发后台同步。
- 清辉服务器支持邮箱注册、登录、退出和自动创建个人工作区。不同账号的数据按工作区隔离；Android 切换账号前会先完成同步，并清理本机任务、通知和外部日历缓存。登录会话使用 Android Keystore 加密保存。
- 在「同步与备份」中登录自己的清辉服务器。Android 冷启动、回到前台、任务变化、通知/小组件操作后和联网后台任务都会同步。
- 外部日历订阅支持公开 ICS / WebCal 和通用 CalDAV。服务器负责抓取、加密保存凭据、展开重复日程并把只读结果同步到客户端；外部日程只出现在日历视图，不进入任务统计、逾期或完成状态。
- `server/` 提供可部署的 Go + MySQL/SQLite 后端，包含版本冲突、增量 revision、mutation 幂等、自然语言 Agent 接口、外部日历连接器、实例管理员和 CLI 调用审计。
- 服务端内置 React 管理后台 `/admin`，可查看注册趋势、用户、CLI 调用、成功率和耗时；React 构建后通过 `go:embed` 进入同一个 Go 二进制。
- `tools/qinghui-cli/` 提供 Go + Cobra 的 `qinghui` CLI；[发布安装说明](tools/qinghui-cli/README.md#安装发布版)同时覆盖 CLI 与 Codex Skill。`.agents/skills/qinghui-tasks` 让 Agent 通过设备登录创建、查询、完成和移动日程。
- 在「思源同步」中填入思源服务器地址和 API Token，可双向同步插件的 `reminder.json`，并读取 `project.json`、`project_folders.json`、`categories.json`、`reminder-settings.json` 显示桌面项目层级、分类和全局/项目自定义看板状态；任务看板状态可在手机端设置。
- 可选配置 S3 兼容对象存储（AWS S3、MinIO 等），将任务和全部清单元数据同步到单个 JSON 对象。使用 SigV4、ETag `If-Match` 与首次创建 `If-None-Match: *` 防止并发覆盖；并发冲突会提示重试，不会静默覆盖。
- 可先只读测试思源连接，再开启自动同步；自动同步会在应用启动、手机任务变更时运行，并在有网络时每 15 分钟尝试后台同步，也可手动同步并查看最近结果与失败原因。关闭自动同步会取消后台任务。
- 写回前会保存最多 5 份本机远端快照；发现桌面与手机同时修改同一任务时保留两端版本，可在同步设置中选择保留手机版或采用思源版。
- 思源 API Token 和 S3 Secret Access Key 使用 Android Keystore 加密保存。远程服务器建议配置 HTTPS；本地 MinIO 可使用 HTTP。
- 可通过系统文件选择器导出或合并导入本地 JSON 备份；备份包含任务、分类、项目、文件夹、看板状态和思源同步状态，不保存服务器地址或 Token。导入只补入本机不存在的 ID。

## 构建

```bash
./gradlew :app:assembleDebug
./gradlew :app:assembleRelease
./gradlew :app:testDebugUnitTest
./gradlew :app:lintDebug
(cd server && go test ./... && go vet ./...)
(cd tools/qinghui-cli && go test ./... && go vet ./...)
(cd web/admin && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build:embed)
```

调试 APK 输出到 `app/build/outputs/apk/debug/app-debug.apk`；R8 优化包输出到
`app/build/outputs/apk/release/app-release.apk`。工程使用本机 Android SDK 的
`local.properties`，该文件不会提交到 Git。当前 release 使用本机 debug 签名，
正式分发前需换成长期签名。

优化包黑盒验收说明见 `tools/android-device-tests/README.md`。

## 服务器与 Agent

```bash
cd server
cp .env.example .env
# 修改 MYSQL_PASSWORD、MYSQL_ROOT_PASSWORD 和 QINGHUI_SECRET_KEY
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

管理后台入口是 `https://<host>/admin`。首个注册账号成为实例管理员；已有实例升级时优先接管默认工作区 owner。管理后台第一版为只读运行时监控，不提供禁用用户、撤销会话等写操作。

Android 在「侧栏 → 设置 → 同步与备份 → 清辉服务器」填入服务器地址，登录或注册账号。首个账号接管现有默认工作区，后续账号自动创建独立工作区。用户系统设计见 [docs/USER_SYSTEM.md](docs/USER_SYSTEM.md)；API、数据模型、管理后台与部署说明见 [server/README.md](server/README.md)、[docs/API.md](docs/API.md)、[docs/DATA_MODEL.md](docs/DATA_MODEL.md) 和 [docs/ADMIN_CONSOLE.md](docs/ADMIN_CONSOLE.md)。

CLI 安装与示例见 [tools/qinghui-cli/README.md](tools/qinghui-cli/README.md)。Agent 使用约定见 [.agents/skills/qinghui-tasks/SKILL.md](.agents/skills/qinghui-tasks/SKILL.md)。
服务端、CLI 与 Skill 的发布和部署流程见 [AI 发布 Runbook](docs/AGENT_RELEASE_RUNBOOK.md)。

## iOS

SwiftUI 客户端工程位于 `ios/QinghuiTasks.xcodeproj`；数据核心与 Android 共用备份 JSON 和思源/S3 协议。开发说明见 `ios/README.md`。

## HarmonyOS

`harmony/` 已提供可构建、签名和安装的 Stage 工程，当前覆盖任务、矩阵、日历和我的四个主分区、
`RelationalStore` 本地任务、中文快速录入、任务编辑 Sheet、重复任务投影、
未来 7 天、已完成策略与归档、清单/分类/标签管理、列表/日/三日/周/月/年六种
日历视图、组合筛选、自定义筛选器、范围搜索、四象限矩阵、浅色/深色主题和
共享 `Qh*` 组件。代理提醒、通知深链和重排逻辑已接入，但当前模拟器未进入平台
代理提醒控制名单，实际通知仍需获批设备验收。账号与 HTTP revision 同步、冲突、
账号切换、外部日历只读订阅、系统分享文本、本地 JSON 备份恢复、可桌面完成的
Form Kit 今日任务卡片和五列周历卡片已接入。独立模拟器已验证 WorkScheduler 系统唤醒，CalDAV 已使用隔离服务验收。第三方公网服务与手机长期后台调度仍待实测。

鸿蒙 0.3.1（6）稳定日程月历滑动、当天日程开合与任务详情遮罩。鸿蒙按安卓的具体操作选择表单。可从清单菜单保存为模板、在看板里移动任务，或从「我的」进入同步设置。清单支持选择颜色，任务可按标题或创建时间排序。[安装与验收记录](docs/DELIVERY.md)

工程路径必须只包含 ASCII 字母、数字、短横线、下划线、点和空格；Hvigor 会拒绝
中文工程路径。工具链、构建、签名和设备验收步骤见
[docs/HARMONYOS_SETUP.md](docs/HARMONYOS_SETUP.md) 与
[docs/harmony/BUILD.md](docs/harmony/BUILD.md)。

## 数据与同步

- 本机任务保存在应用私有目录的 SQLite 数据库中。
- 配置清辉服务器后，服务器是主同步链路；Android 以本地 SQLite 继续离线工作，联网后通过 revision 增量拉取并推送脏数据。
- 服务器模式记录 `serverVersion`、`serverRevision` 和远端冲突快照；版本冲突保留两端，不静默覆盖。
- 外部日历账户和订阅保存在服务器；订阅 URL 与 CalDAV/ICS 密码使用 AES-GCM 加密，客户端只收到日历元数据和展开后的只读日程。
- 外部日程缓存保存在独立的 `qinghui_external_calendars.db`，不会混入任务表；切换任务的数据源不会删除或改写订阅缓存。
- 思源连接设置用于访问 `siyuan-plugin-task-note-management` 的任务、项目、文件夹、分类和看板配置 JSON；同步保留 `repeat`、`reminderTimes` 等任务字段，任务文件使用 `/api/file/getFile` 与 `/api/file/putFile`。
- 检查清单以 `checklistItems` 数组写入思源任务 JSON，并包含在本地 JSON 备份和 S3 对象中；SQLite v9 会从已有思源同步快照迁移此字段。
- 任务标签以 `tagIds` 写入思源任务 JSON，项目标签元数据写入 `project.json.tags`，并随本地备份和 S3 对象同步；SQLite v10 会从已有思源同步快照迁移标签。
- 手机新建项目追加到思源 `project.json`；项目重命名、归档/恢复会按 `updatedTime` 合并写回，归档不会删除任务。文件夹字段作为兼容元数据保留，手机端暂不提供文件夹管理。分类名称和颜色会写入 `categories.json` 并按 `updatedAt` 合并。
- 分类只允许在没有本机任务引用时删除；删除标记会随 S3 和思源同步，其他设备收到后会把仍引用该分类的任务转到“生活”，避免悬空分类。
- S3 同步在「同步与备份 → 配置 S3 兼容存储同步」中设置 Endpoint、Bucket、对象路径、Region 和密钥，现作为可选备份，不与服务器模式同时自动覆盖主数据。
- 原始滴答清单 APK 仅供本机静态分析，不属于应用资源或 Git 提交内容。

## 许可证

项目代码采用 [MIT License](LICENSE)。第三方组件和图标继续遵循各自许可证，
见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

安全问题请按 [SECURITY.md](SECURITY.md) 使用 GitHub Security Advisories 私密报告，
不要在公开 Issue 中披露未修复漏洞。
