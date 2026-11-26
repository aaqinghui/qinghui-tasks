# 清辉清单交付说明

## 安卓功能批次的试用包

在 `android` 分支为本批递增版本码，把 `:app:assembleTrial` 加入本批 Gradle 构建。成品为
`app/build/outputs/apk/trial/app-trial.apk`。沿用 `com.qinghui.tasks.trial` 和上一试用版签名，方便手机直接覆盖更新。
在独立设备上用待发送的签名 APK 覆盖上一版，从产品正常入口完成本批的主要操作。安卓开发以版本码、摘要和归档路径确认成品可外发，负责人随即把 `清辉清单试用-<版本号>-<版本码>.apk` 附到原需求飞书话题，核对文件回执。随包写明版本、改了什么和可直接试用的入口。连续两批交付时，把相应改动写在各自的包名旁。原文件与设备证据一同归档，后续内容有变动就递增版本码。其余回归结果可随后补报。

## Android 1.7.7 试用

推荐安装 `清辉清单试用-1.7.7-40.apk`。在来源页切换搜索范围时，保留标题、输入框、键盘焦点和底栏。新增与编辑任务共用排期面板，可选择时点、跨日时间段、全天、提醒和重复。任务属性沿用设置页分组，普通任务收起空的旧关联字段。[手册第 3 页](../design/ui-guide.html#p3) · [第 9 页](../design/ui-guide.html#p9)

- 包名 `com.qinghui.tasks.trial`，版本码 40，最低 Android 8.0。覆盖 39 后打开原主页，安装时间保留。原话题附件 `<internal-evidence>` 的下载副本、成品和设备所装 APK 的 SHA-256 均为 `d9ff2dc268f399dfb01c16e783cf96585cdacb6ede4a8966efc764163e0f23c4`。
- Android 分支提交 `c73e2ad`（原页搜索）、`8fce443`（排期与属性）、`9ff6f33`（版本）和 `bae9f0e`（保留搜索专属外观，最终构建点）。145 项 JVM 测试、7 项相关设备用例通过，Lint 零错误。模拟器复核「今天」的跨范围查询、从结果返回、普通任务属性、保存单个时点和时间段，以及「最近删除 → 原筛选器 → 桌面 → 重开」。
- 设备为独立 Android API 36 模拟器 `emulator-5588`。构建、验签、功能测试及模拟器截图保存在 `<artifact-root>/android/artifacts/qinghui/1.7.7-40/evidence/`。

## Android 1.7.6 试用

历史版本 `清辉清单试用-1.7.6-39.apk`。侧栏选中的日程视图就是任务主页，选中收集箱、今天、未来 7 天、所有任务、清单、分类或自定义筛选器后，返回一次就到手机桌面。侧栏的「历史记录」包含已完成和最近删除。从管理新建清单或分类，退出管理时继续显示原主页。[界面手册第 10 页](../design/ui-guide.html#p10)

- 版本码 39，包名 `com.qinghui.tasks.trial`。在独立 API 36 模拟器上用原签名从 37 覆盖至 38 再至 39，核对首次安装时间及任务内容。39 安装文件、归档和原话题附件 `<internal-evidence>` 的下载副本 SHA-256 均为 `851d281cbf3f852ee8f8785abf3f77767c326a4c711ad02d0a1b3c459f5f941c`。
- 已在有实际任务的自定义筛选器上走通「最近删除 → 返回原筛选器 → 手机桌面 → 重开」。也在最近删除里从系统最近任务划掉应用，再经桌面启动，恢复了保存的筛选器。额外核对清单、系统筛选、分类和历史记录，详情见 `android` 分支的 `docs/android/DEVICE_ACCEPTANCE.md` 及成品同级 `evidence/`。
- 平级主页提交 `2c79304`，管理页修正 `a66e46b`，版本 `5f654e4`。144 项 JVM 单测和 4 项相关 Android 设备用例通过，Lint 零错误。
- 同话题较早的 `清辉清单试用-1.7.5-38.apk` 已修正主页返回与恢复。39 另外修正从管理新建清单或分类时切走原主页的问题。

## Android 1.7.4 试用

历史版本 `清辉清单试用-1.7.4-37.apk`，可直接覆盖 1.7.3（36）。从侧栏选择清单、分类或筛选后，一次返回恢复「今天」的标题、日期和任务。经侧栏进入设置后返回原页面。点长正文进入编辑时，面板、保存栏和当前行一起跟随键盘。设置与其他整屏入口共用转场。[设计手册第 9 页](../design/ui-guide.html#p9)　[第 10 页](../design/ui-guide.html#p10)

- 包名 `com.qinghui.tasks.trial`，版本码 37，最低 Android 8.0，沿用 36 签名。SHA-256 为 `c7a444897b57252e8a08cbee6e0ed990cdfefd697ec3866cbb8ea18d4d99d3fc`。原话题附件 `<internal-evidence>` 的下载副本与设备上安装的 APK 一致。
- 独立 API 36 模拟器完成覆盖、冷启动、侧栏切换与返回、「生活 → 设置 → 外观」逐层返回，以及 60 行任务点第 20 行编辑。144 项 JVM 单测通过，六项相关设备用例通过，Lint 零错误。原始记录在 `<artifact-root>/android/artifacts/qinghui/1.7.4-37/evidence/`。
- 导航实现 `79f9d13`，正文与键盘 `55684c8`、`0c7f5b8`，版本 `33c33a7`。常规交付只做功能验证。性能专项由需求方明确发起。

## Android 1.7.3 试用

上一版为 `清辉清单试用-1.7.3-36.apk`，可覆盖 1.7.2（35）。这一版同时包含长正文光标避让、设置五个整屏子页的前进与返回。从设置打开外观后，可用顶栏按钮返回，或从屏幕边缘拖住、回拖取消。从「我的」进入则返回「我的」。[界面规范及图解](DESIGN.md#navigation-motion)

- 版本码 36，包名 `com.qinghui.tasks.trial`，最低 Android 8.0，沿用 35 的签名。APK 的 SHA-256 为 `bbf9e7260dbd1fbbf0d463c3385ca21fdc9ab68ce62aa432b7bc8378dfa2ff66`。原话题附件 `<internal-evidence>` 回读与覆盖安装文件一致。验收材料在 `<artifact-root>/android/artifacts/qinghui/1.7.3-36/evidence/`。
- 在 API 36 模拟器上，五个入口均已打开并返回。侧滑按住时子页移动 452 px，撤回后恢复原位。关闭系统动画、经「我的」进入再返回、键盘焦点回到原按钮、两套文字布局方向以及 60 行正文的第 20 行编辑均已核验。Debug、Trial、Release、143 项 JVM、9 项定向设备检查与 Lint 通过。
- 代码 `87e3075`，版本 `4f3a544`，键盘焦点回归 `205226e`，设备记录 `ca3d3b5`，共享规范 `a50aed4`。设置转场按 Tier B 验收。大数据量下主分区和月历的已知性能结果见下一节的 35 版测量。

## Android 1.7.2 试用

试用包 `清辉清单试用-1.7.2-35.apk` 可直接覆盖 1.7.1（34）。在长描述靠下的位置点一下，键盘弹出时，正文会滚动到正在编辑的行。独立 API 36 模拟器用同一条 60 行任务作升级对照，点击第 20 行后，35 在输入第一个字前完整显示该行，后续文字插在原字符位置。

- 版本码 35，包名 `com.qinghui.tasks.trial`，原签名，最低 Android 8.0。SHA-256 为 `1c93351b115d8794fef133d084d9084a86bf259a27cfcc3e97ae807d9b168200`。原话题文件 `<internal-evidence>` 的下载副本已核对。构建和设备证据位于 `<artifact-root>/android/artifacts/qinghui/1.7.2-35/evidence/`。
- 代码 `e7bc9a3`，构建 `f7789ff`，设备记录 `fdbd39e`。Debug、Trial、Release、JVM、Lint 和 71 项设备交互通过。Release 500 条任务下快速录入的三次键盘间隙均为 0 px。主分区点击最大 487.64 ms，切换与月历展开的帧 P95 分别为 159.24 ms 和 155.16 ms，高于既定门槛。

## Android 1.7.1 试用

该批安装包为 `清辉清单试用-1.7.1-34.apk`，可直接覆盖 1.7.0（33）。在任务详情的把手或正文上拖，面板跟随手指移动。手指停住、回拖时均可控制位置，松手后按本次手势展开或收回。[设计手册第 9 页](../design/ui-guide.html#p9)

- 试用包 `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 34。APK v2 签名通过。SHA-256 为 `050a34f6bfe9afa66f8ecb032a7ebc901cadfeb8fd43d1d56e3477afadf64538`。原话题附件 `<internal-evidence>` 的下载副本与设备上覆盖安装的文件一致。归档在 `<artifact-root>/android/artifacts/qinghui/1.7.1-34/`。
- 独立 API 36 模拟器上，同一个短任务在 33 上向上拖 350 px 后按住，面板位移为 0。34 上越过手势识别距离后，再上拖 230 px，面板上移 230 px。停住时位移为 0，回拖 150 px 时，面板也下降 150 px。长描述从正文起拖也能控制面板，进入全屏阅读后点文字可编辑。证据在版本目录的 `evidence/checks.json` 和 `evidence/device/`。
- 安卓修复 `cb04527`，构建 `c3754ce`，共享设计 `dbd27c2`。Debug、Trial 和 Release 构建成功，JVM 142 项、定向设备用例 8 项通过，Lint Debug 零错误。本次验证详情手势与相关回归。主分区及月历的大数据量性能沿用 1.7.0 的记录。

## Android 1.7.0 试用

历史试用包 `清辉清单试用-1.7.0-33.apk`，支持从 1.6.0（32）覆盖更新。已有任务按内容高度从底部进入阅读面板，上滑可全屏，点文字再编辑。「安排今天」在日期旁，「每周回顾」在更多菜单。筛选器开关开启时显示白色圆点。[设计手册第 9 页](../design/ui-guide.html#p9)

- `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 33，2,466,902 字节，APK v2 验签通过。SHA-256 为 `fdc20410cc2f7d84bb05e60a9d429a64e13ae7e410b587a461e1d8f60f98ce0b`。飞书原话题的附件 `<internal-evidence>` 已回读取证，和设备上的签名 APK 摘要一致。
- 今天页 `c88d4f4`、开关 `34b5589`、详情 `9d365ae`、版本 `bf6c01c`、共享设计 `3c62213`。同一签名包核对了覆盖升级、长短详情、全屏阅读、文字编辑、保存与放弃，以及深色 200% 字号。单元测试 142 项通过。Lint Debug 0 个错误、98 个警告、12 条提示。设备交互 69 项通过。
- 独立模拟器的一轮 500 条任务 Release 测试中，切换主分区到内容可读中位 331.01 ms，最慢 433.22 ms，目标低于 300 ms。切换分区和展开月历的窗口帧 P95 分别为 119.98 ms 和 144.21 ms，目标不高于 25 ms。快速录入三次键盘间隙依次为 0、0、0 px。键盘贴合用例通过，导航延迟用例未通过。 记录在安卓分支的 `docs/android/DEVICE_ACCEPTANCE.md` 与版本归档 `<artifact-root>/android/artifacts/qinghui/1.7.0-33/evidence/`。

## Android 1.6.0 试用

历史试用包 `清辉清单试用-1.6.0-32.apk`。可直接覆盖 1.5.0（31）。在「管理 → 筛选器」统一查看系统项、自定义项与侧栏可见性。结果页编辑原筛选器后继续查看当前结果。显示模式、字号、品牌色和动态取色点选即生效。图解见[设计手册第 7、8 页](../design/清辉清单界面设计手册.pdf)。

- 包名 `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 32，2,450,518 字节。APK v2 验签通过，SHA-256 为 `b671e548cbc90f53ff96ef22c04c0fc99760365f3c55142f8f8617d5f2b3c831`。飞书原话题附件 `<internal-evidence>` 下载文件与独立设备覆盖安装的 APK 一致。
- 安卓功能提交 `4ceef68`、`0a676ba`，试用构建提交 `22eb90c`。共享设计提交 `5be45e2`。签名包设备走查覆盖保存与取消、隐藏与恢复、收集箱、即时外观和重启。JVM 141 项通过，Lint Debug 为 0 个错误、98 个警告及 11 条提示。设备交互 68 项通过。
- 500 条任务的 Release 基准在独立模拟器上运行一轮。点击到内容可读中位 341.00 ms、最慢 408.62 ms。切换分区与展开月历的帧 P95 分别为 116.87 ms 和 142.05 ms，目标为 25 ms。快速录入三次键盘间隙为 0、0、0 px。本轮未达到项目性能目标。两项设备性能用例中，键盘贴合通过，导航用例因最慢点击超过 300 ms 失败。原始材料在 `<artifact-root>/android/artifacts/qinghui/1.6.0-32/evidence/`。

## Android 1.5.0 试用

历史试用包 `清辉清单试用-1.5.0-31.apk`，可从 1.4.6（30）直接覆盖升级。底栏「我的」与侧栏「设置」共用分组首页，外观模式、字号和品牌色可直接点选。清单的筛选和模板位于更多菜单。390dp 宽、标准字号的同一象限，短任务卡从 64dp 降至 48dp，同一批任务从完整显示 3 条增加至 5 条。设计样例见[手册第 2 页和第 7 页](../design/清辉清单界面设计手册.pdf)。

- 试用包 `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 31，2,450,518 字节。v2 验签通过，SHA-256 为 `ddbdb6f93fab3899250a2d4554cb17baaf0bb2db74f025d340541f5d3a06ab27`。在独立 API 36 模拟器上从上一版覆盖安装，原合成任务和安装时间保留。飞书附件 `<internal-evidence>` 的下载副本、原文件和设备安装文件三者摘要相同。
- 矩阵 `db65437`、清单菜单 `2388504`、我的和外观 `ca645a1`、首页标签排版 `80deeb0`。共享方案 `ed8508d`，用户维护主题的规则整理已列入[路线图](ROADMAP.md#用户维护的主题)。
- 已核对两个设置入口、二级返回、直接选择色样、预览、模板与筛选，以及 200% 字号。JVM 140 项和设备交互 65 项通过，Lint 无错误。独立模拟器一轮 500 条任务 Release 基准未达到性能目标。主分区点击到可读内容中位 353.31 ms，最慢 454.03 ms。切换分区与展开月历的窗口帧 P95 分别为 136.98 ms 和 147.88 ms。快速录入三次键盘间隙为 0、0、0 px。
- 归档位于 `<artifact-root>/android/artifacts/qinghui/1.5.0-31/`。安卓分支的 `docs/android/DEVICE_ACCEPTANCE.md` 列出复验步骤及截图文件名。

## Android 1.4.6 界面试用

历史试用包 `清辉清单试用-1.4.6-30.apk`，支持 Android 8.0 及以上。试用包可覆盖 1.4.5，原版与试用版仍各自安装。导航提交 `6a51e1c`、页面与待办提交 `b24630f`、版本提交 `622fce7`。入口、返回层级与项目设计依据见[设计手册](DESIGN.md#navigation-and-input-review)。

- 归档 APK 为 2,450,518 字节，包名 `com.qinghui.tasks.trial`，版本码 30。SHA-256 为 `402d9790e46135f0c58c5da77cc844af0d771a32f2467f03b0ca4da64de29451`。独立 API 36 模拟器从已发的 29 覆盖安装，原合成任务和首次安装时间保留。APK v2 验签通过。飞书原话题文件 `<internal-evidence>` 的回读摘要与设备一致。
- 实际走通编辑待办的输入、关闭、完成，计划的选入、保存、重进与移出，以及十二个侧栏入口的原位返回。日历二级菜单用系统边缘手势逐级关闭，点击外部直接回日历。浅色标准字号下，单行任务标题与勾选中心差从 48.5 px 降到 0.5 px，待办面板与软键盘之间为 0 px。
- JVM 137 项和设备交互 63 项全部通过，Lint 无错误。独立模拟器的一轮 500 条任务 Release 基准未达到性能目标。主分区点击到内容可读最慢 966.83 ms，Tab／月历展开帧 P95 为 235.56／253.35 ms。快速录入的三次键盘间隙均为 0 px。当前交付为界面试用包。
- `<artifact-root>/android/artifacts/qinghui/1.4.6-30/` 归档安装包、七页《清辉清单安卓界面设计》PDF、侧栏中间帧、同数据改前改后截图与日志。设计契约提交 `65aad62`，安卓验收记录提交 `00d0ba1`，逐项结果见该分支的 `docs/android/DEVICE_ACCEPTANCE.md`。

## Android 1.4.5 界面试用

上一版安装包为 `清辉清单试用-1.4.5-29.apk`，Android 8.0 及以上。应用在 `android` 分支，界面提交 `499053c`，版本提交 `8ad483b`。清爽和紧凑共用任务工具栏，清单与优先级可原位收起。空标签筛选和空侧栏分组按数据出现；每周回顾以任务行打开改期。新页面与改版入口见[页面与控件规范](DESIGN.md#ui-copy-and-interaction)。

- 签名试用包为 2,450,522 字节，SHA-256 `71b0d7abdd2d6638f15cab4d756d935913d87d9282acdd17d275721177e7dcdc`，包名 `com.qinghui.tasks.trial`，版本码 29。已从已分发的 28 覆盖安装，首次安装时间与原合成任务保留。从原话题附件 `<internal-evidence>` 重新取回的文件与设备安装文件摘要相同。
- 独立 API 36 模拟器复核了任务编辑、更多属性、筛选、收集箱与优先级切换、每周回顾与空清单侧栏。此外实际打开快速录入中的首个标签创建表单，并测试清单、优先级与更多的同位置点击。390dp 宽的标准字号下，六枚编辑工具在同一行；保存任务仍可直接触达。
- Debug、Trial、Release 和两种测试 APK 均完成构建。137 项 JVM 单测全过，Lint Debug 为 0 error、97 warning、11 hint。安装包、界面评审 PDF 和设备记录归档在本机 `<artifact-root>/android/artifacts/qinghui/1.4.5-29/`。

## Android 1.4.4 界面试用

已归档的试用包为 `清辉清单试用-1.4.4-28.apk`，包名 `com.qinghui.tasks.trial`，Android 8.0 及以上。视觉提交 `2c32f29`，版本提交 `abc8b3c`。图解见安卓逐页设计方案。 [逐页设计方案](DESIGN.md#android-ui-review-144)

- 成品 2,425,138 字节，SHA-256 `3398698db67a53eb1e4c178864d53164a3ac1a1ecd72937506681ad19e6774fe`，APK v2 签名与此前试用版一致。飞书文件回执 `<internal-evidence>` 回读的字节摘要与归档、设备安装文件相同。
- 独立 API 36 设备从已分发的 1.4.2（26）直接覆盖安装，首次安装时间及原有合成任务保留。由侧栏进入设置和外观，由底栏进入矩阵和日历，实际打开任务编辑、快速录入与月视图。共用同一组日期和任务的截图在版本归档的 `evidence/`。
- Debug、Trial、Release、测试 APK 构建通过，136 项 JVM 单测通过；Lint 为 0 error、97 warning、11 hint。当轮 58 项器测有 2 项未通过，分别涉及待办入口定位和窄屏 S3 清除操作。500 条性能基准在这一版尚未运行。

## Android 1.4.3 全局布局内部回归

内部回归使用 `清辉清单试用-1.4.3-27.apk`。从「侧栏 → 设置 → 外观」选择「清爽分组」或「紧凑布局」。点「预览草稿」可先看四象限纵排、看板和日历等变化。点「应用」保存，也可以只改一个页面，例如把矩阵恢复为四格、保留其他页面的紧凑布局。矩阵与看板任务卡通过底色、色条和间距区分，键盘焦点另有提示。 [全局布局设计稿](../design/layout-preview-v2.html)

- 安卓 `2f41086` 包含外观入口修复 `d6abdd3`、卡片调整 `421343f`、深色预览前景修复 `111ebe7`、页面状态与导入上限修复 `11609ad`，以及模板和最近删除页的区块排序 `6e50d5c`。成品为 2,425,142 字节，SHA-256 为 `c8d44ebca8d1255bdb45606309ad6401ca851843dca4e1263977a936738379f6`。包名 `com.qinghui.tasks.trial`，最低 Android 8.0。v2 签名证书与旧试用包相同，包内布局目录和令牌与项目源文件一致。
- 独立 API 36 模拟器从已分发的 26 覆盖到 27，保留合成任务。由侧栏进入外观，实测草稿纵排、取消、应用和进程重启；重启后「矩阵用四格、编辑页底部保存」两项单页设置均生效。两份原始截图中，「预览场景」标题的前景从黑色变为 `#E7EBF5`，与同一深色背景 `#0E1118` 的对比度从 1.11:1 提升为 15.83:1。
- 鸿蒙使用同一份规则。`ab21000` 接入主页面，`d74d8f5` 接入二级页和浮层，`0b75482` 接入 Form Kit 正文，`3ecca79` 更新矩阵、看板和年历卡片。签名调试 HAP 已通过完整性检查，在独立 API 26 模拟器安装启动，并从正常入口核对了矩阵卡片。矩阵画面对应 `3ecca79`。最终 `8bd486b` 另接入独立浮层，归档 HAP 的 SHA-256 为 `2cb749d85f7878b121fafba52a05b38ebfbdcfa51564e91b97eff88bd6dbf7a0`。本地 Hypium 241 项通过，设备尚待复验单页覆盖、大字号和桌面卡片。

首轮 27 交互回归 58 项通过。后续 `34bda64` 深色菜单修正另存内部候选，SHA-256 为 `32e7b66b2ec517da8419b71356d2ab9a3d7cba829b46b1644040c4a94c35153d`。

已分发的 1.4.2（26）对应 `50506b1`，APK 为 2,408,754 字节。原话题下载文件和本机归档的 SHA-256 均为 `b496fc58bb05fc01e0ff708c20e9a6296095c180259c7239c886aaad0a9da240`。这份包已从正常入口实测预览、取消和应用，重启后保留了矩阵和编辑页的单独设置。深色预览的「预览场景」标题颜色在版本 27 修正。

## Android 1.4.0 首个外观试用包记录

已通知原话题暂停试用版本 24。该包可覆盖安装并启动，随后从「侧栏 → 设置 → 外观」进入时闪退。独立 API 36 模拟器的 `AndroidRuntime` 记录显示旧版主题规则的正则表达式在 Android ICU 初始化时抛出 `PatternSyntaxException`。原包与回执保留用于追溯。

- `android` 分支的 `dd02e33` 接入配置，`6c2dbb0` 接入主页面和预览，`c0c75bb` 接入二级页，`322a1e4` 接入桌面小组件。包内的页面目录与设计令牌已和 `main` 的 `6425a8a` 核对。
- APK 为 2,408,758 字节，SHA-256 为 `598ae4fcf8d49f0b3e47a2412b8f04df6c86751d8efc5286b323e51bed4cd540`。包名为 `com.qinghui.tasks.trial`，v2 签名通过，证书与 1.3.2 相同。已在独立无窗口 API 36 模拟器 `emulator-5588` 从 1.3.2（23）覆盖更新到 1.4.0（24），系统保留首次安装时间，新版启动成功。
- 两端的实际规则解析器双向交换了五份主题，涵盖布局、单页控件覆盖、显式主题色及旧版变量。两端也都拒绝了十份无效输入。Android 试用包所对应的构建通过 136 项 JVM 单测。

## Android 1.3.2 手机试用

「清辉清单试用」1.3.2（23）支持 Android 8.0 及以上，可覆盖更新 1.3.1。飞书原需求话题中的文件名为 `清辉清单试用-1.3.2-23.apk`。

- **设计与入口**　[界面设计手册](../design/ui-guide.html) 版本 `ecee623`。底栏「矩阵」的四块分区保留各自的整块底色，任务卡使用中性表面。进入「搜索」可以看到两枚等宽范围按钮，当前范围有勾选标记。每条全局命中结果单独成卡，标题和来源可一起点开。对应手册第 2–4 页。
- **构建来源**　`android` 分支 `7d05e0a` 恢复象限底色，`851a87f` 调整范围按钮，`63ecad3` 整理结果卡，`223eaf1` 与 `67ad8ac` 调整任务列表、看板和日历边界。`f3582a7` 将试用包递增至 23。
- **本地验证**　Android JVM 128 项通过，Lint 为 0 个错误。平台组件与手册页码的对应关系记录在 `android` 分支 `a228141` 的 `docs/android/COMPONENTS.md`。
- **成品核对**　APK 为 2,294,380 字节，SHA-256 为 `01d3d2d8f92eacfe4493982619cb3f07d75b023ab8b710e54c1211bae7863b2e`。成品包名为 `com.qinghui.tasks.trial`，APK v2 验签通过，证书与上一版一致。实际设备上的视觉与覆盖更新体验留待阶段回归。
- **同版鸿蒙设计实现**　`harmony` 分支的 `f890673`、`9fd5df3` 和 `7de3d6c` 分别对应四象限、搜索、列表及日历边界。对照设计稿调整了搜索页顺序，输入框在上，范围与结果依次在下。`8913ab8` 的 `docs/harmony/COMPONENTS.md` 标注各页与 ArkUI 组件的对应关系。本机 Debug HAP 构建成功，Hypium 218 项通过。手机视觉待阶段回归。

## Android 1.3.1 手机试用

`清辉清单试用-1.3.1-22.apk` 适用 Android 8.0 及以上。安装后打开「清辉清单试用」。已安装 1.3.0 的手机可直接覆盖更新。

- 应用统一了页面与控件的中性底色。日历、任务编辑、日期面板和筛选菜单使用同一套颜色，当前日期、选中项、优先级与主要操作保留各自的强调色。
- 从任务页、日历、矩阵和侧栏打开任务搜索，默认搜索当前工作区的全部清单。输入完整标题或连续几个字即可查找，切到「当前范围」可按原日期、清单或筛选条件查看。
- 本包来自 `android` 分支的 `c85dbb3`，`versionCode 22`，大小 2,294,380 字节，SHA-256 为 `d0c2aff243099ae50bca8f0c32168f24c5481a8b268512f19f9045c1a34335b3`。包名 `com.qinghui.tasks.trial`，APK v2 开发签名与 1.3.0 相同。
- 在 API 36 模拟器上覆盖安装 1.3.0 后，设备中的 APK 与飞书附件校验值一致。原试用库里的任务从周历搜索可以找到，切换到「当前范围」可排除本周以外的任务。
- 清辉蓝配色下，月历展开面板、编辑表单和周时间网格的主体取样在浅色模式均为 `#FFFFFF`，深色模式均为 `#171B24`。两种模式均保留选中和分类标记。

## Android 1.3.0 手机试用

首次独立试用包为 `清辉清单试用-1.3.0-21.apk`，版本 `1.3.0`、`versionCode 21`，支持 Android 8.0 及以上。包名为 `com.qinghui.tasks.trial`，可以和原版并存，两者分别保存本地任务。打开「今天 → 安排今天」可体验手选和排序。 [本批八项功能](adr/0002-personal-planning.md)

在 `android` 分支的试用包提交 `4f18b36` 运行 `./gradlew :app:assembleTrial`，R8 优化包输出到 `app/build/outputs/apk/trial/app-trial.apk`。本地任务可离线使用。跨端同步今日计划、模板和看板列需使用包含 `06a0981` 的服务端版本。

- APK 大小为 2,277,272 字节，SHA-256 为 `d384625706fc38581711da9eb66615400d707a6d3b8b3a8cb8d6a7f696218103`。
- 试用包通过 APK Signature Scheme v2 验签，开发证书 SHA-256 为 `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。
- 在 API 36 模拟器 `emulator-5556` 上，1.2.0 原版与 1.3.0 试用版同时安装。试用版启动进入主界面，设备上的 APK 与附件 SHA-256 一致，桌面「新任务」快捷方式指向试用版。
- 本次复用八项功能的阶段回归记录。500 条任务下的切页和月历展开帧耗时仍需稳定设备复核。 [阶段结果](ROADMAP.md)

## 1. 上一批集成交付（Android 1.2.0）

- 推荐安装包（R8 优化，1.2.0 / versionCode 20）：`app/build/outputs/apk/release/app-release.apk`
- Release 大小：`2,128,068` 字节（约 2.0 MiB）
- Release SHA-256：`2c4ebefc1667ca9c5e1d843ffc51ba60960aaf4011801ba65c742a75c5f113be`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`91da1aa077140cf8b8c31fbee647a93297bb1523faf2055a7c1f062d77766a9e`
- Harmony 模拟器调试 HAP：`4,786,494` 字节，SHA-256
  `d5c4851742d0d34654ca477967a0c7f445305a6082fb646cdb36afd03fed5e31`。
- Harmony 真机调试 HAP：`4,787,944` 字节，SHA-256
  `71ceb9f46739c1de0585b6ec3001a940a60394b890527b66bed344ca6a7cc12d`；
  使用用户华为调试证书和真机调试 Profile，仅适用于已登记设备，不是正式发布签名。
- 服务器：`server/`，Go 1.24 + GORM，生产 MySQL 8.4 / 开发 SQLite
- 外部日历：ICS / WebCal 与通用 CalDAV 连接器
- 主工程说明：`README.md`
- Agent 开发规范：`AGENTS.md`
- 用户系统设计：`docs/USER_SYSTEM.md`
- 性能红线：`docs/PERFORMANCE.md`
- 数据模型与 API：`docs/DATA_MODEL.md`、`docs/API.md`

## 2. 本次功能

- Android 品牌组件层完成全量接入：`QhButton`、`QhTextButton`、`QhIconButton`、`QhOutlinedTextField`、`QhCheckbox`、`QhSwitch`、`QhRadioButton`、`QhFilterChip`、`QhAlertDialog`、`QhDropdownMenu`、`QhTopAppBar`、`QhBottomBar`、`QhFloatingActionButton`、`QhCircularProgressIndicator`、`QhHorizontalDivider`、`QhSnackbarHost`、`QhDatePickerDialog`、`QhTimePickerDialog`。
- 主底栏、分类/筛选/日期 chip、任务完成框、设置页、快速录入、任务编辑器、重复设置、同步设置、外部日历和管理页均已迁移到自有组件。
- 原生 `DatePickerDialog`/`TimePickerDialog` 已从可达界面移除，日期和时间统一使用项目滚轮/月历选择器。
- 顶栏、弹窗、菜单、Snackbar、开关、单选和输入框不再直接显示 Material 默认皮肤；Material 只作为行为和组合底层。
- 设置页版本号改为从安装包读取，不再硬编码。
- 底栏、chip、checkbox、switch、radio、输入框、日期选择器和时间选择器均有设备回归；
  当前 Compose 交互回归 44 项，独立 R8 设备用例 2 项。
- Android 主壳已拆至 1994 行，新增 `MainShellState`、任务命令规划/协调器、
  重复提醒序列化边界、`SyncController`、设置导航/文件 launcher、外部日历页面
  和 2000 行结构门禁；视觉、数据字段和同步语义未变。
- HarmonyOS 已提供独立 Stage 客户端，覆盖任务、快速录入、编辑器、未来视图、
  已完成策略/归档、清单/分类/标签管理、组合筛选、自定义筛选器、范围搜索、
  六种日历、矩阵、共享行为向量、代理提醒代码，以及账号/安全会话、HTTP revision
  同步、冲突、账号切换、外部日历只读层、系统分享、JSON 备份和 Form Kit 今日任务
  卡片；WorkScheduler 后台同步和真实 CalDAV 夹具端到端已接入。
- 新增双设备 HTTP 同步契约与临时 SQLite/httptest 执行器，固定 mutationId 幂等、
  revision pull、409 冲突信封、tombstone、metadata/filters 和跨工作区隔离语义。
- Harmony 已接入账号登录/注册、Asset Store 会话、schema v4 同步字段、
  metadata/pull/push/filters、409 冲突保留/解决、401 回登录和账号切换前同步。
- Harmony 已接入外部日历订阅、只读事件和独立缓存数据库；外部日程不进入任务、
  Today 或矩阵统计，退出/切换账号会清理旧缓存。
- Harmony 已接入系统分享接收扩展：纯文本、链接和 HTML 分享会打开快速录入并预填，
  保存前不自动建任务；通知深链、普通启动和分享启动使用独立队列。
- Harmony 本地 JSON 备份与 Android 格式兼容，合并导入只补入缺失 ID，并保留
  `dirty`/服务器版本重置和提醒重排语义；备份不含 Token、密码或外部日历凭据。
- Harmony 已接入 Form Kit 今日任务卡片：2×2/4×4、浅色/深色、空态、接下来、
  200% 字体和卡片深链均已设备验证；定时刷新与真机恢复仍待补测。

## 3. 验证结果

| 验收项 | 结果 |
| --- | --- |
| Android Debug / R8 Release 构建 | 通过 |
| Kotlin JVM 测试 | 105 个通过 |
| Compose UI 设备测试 | 46 个通过；R8 独立设备用例 2/2，清理数据后通过 |
| Harmony Hypium | 177 个通过，Failure 0 / Error 0 |
| 双端行为向量 | 25/25 通过；字段错误、缺 id、多 id 三个负样例均能阻断 |
| HTTP 同步契约 | 两次干净运行均 9/9 场景、32/32 步骤；失败清理通过 |
| Harmony 真实 HTTP 验收 | 临时服务/合成账号：推送、拉取、离线、双冲突、401、筛选器 tombstone、账号切换、重启恢复 |
| Harmony 外部日历验收 | 合成 ICS 13/13；真实 CalDAV 夹具主 UI 37/37、账号清理 5/5、协议 9/9；错误缓存、重启恢复和退出清理通过 |
| Harmony 后台同步 | WorkScheduler `91001` 真实系统唤醒；后台 pull 1 / push 1，revision 1→2，dirty 清零 |
| Harmony 分享与备份验收 | 系统分享面板可见、文本/链接预填和保存通过；JSON 备份导出、合并、重复导入跳过和 RDB dirty 检查通过 |
| Harmony Form Kit 验收 | 2×2/4×4、浅色/深色、空态、接下来、200% 字体、深链和任务计数刷新通过 |
| Android 外部日历真实链路 | Go 服务/临时 SQLite/合成 ICS 的 8/8 设备场景通过；任务/矩阵隔离、错误缓存和重启恢复通过 |
| Go 测试 | 14 个通过（含旧库复合主键迁移） |
| Go race detector / vet | `go test -race ./...`、`go vet ./...` 通过 |
| Go Linux 交叉编译 | `CGO_ENABLED=0 GOOS=linux GOARCH=amd64` 构建通过 |
| Android lint | 0 error，83 warning，5 hint |
| Release 设备安装 | `emulator-5556` 实际版本 `1.2.0 (20)`，冷启动正常 |
| 多用户隔离 | 通过：用户 A/B 不同工作区；B 访问 A 的任务 404；B 的收集箱和今天为空 |
| 注册与登录策略 | 通过：首个账号接管 `ws_default`；重复邮箱冲突；错误密码 401；邮箱大小写不敏感；关闭注册返回 403 |
| 会话生命周期 | 通过：退出撤销当前会话；修改密码后旧会话和旧密码失效，新密码可登录 |
| 登录限流 | 通过：同一邮箱连续 8 次失败后第 9 次返回 429 |
| CLI | 通过：`login → whoami → list → logout` 连接真实 MySQL 服务 |
| Android ↔ MySQL 同步 | 通过：登录后拉取元数据与任务，账号卡片显示正确工作区和同步结果 |
| 测试数据清理 | 通过：最终数据库 `users=0 sessions=0 tasks=0`，默认工作区未认领 |

### 3.1 500 条任务 Release 性能

设备为 `emulator-5556`（`qinghui_visual_api36`）。最终集成候选重新执行了 500 条
Release 设备用例，结果为：

| 指标 | 结果 |
| --- | --- |
| 15 次 Tab 切换，点击到辅助内容 | 中位 `240.44ms`，最大 `326.25ms` |
| Tab 窗口帧 P95 | `63.78ms` |
| 月历展开帧 P95 | `66.25ms` |
| GPU 单阶段 P95 | `26.62ms` |
| 快速录入 IME 间隙 | 单独运行 `0px`，整套用例偶发窗口状态失败 |

门禁要求点击最大 `<300ms`、Tab/展开 P95 `<=25ms`，本轮未通过。逐帧阶段显示
Compose layout P95 仅 `0.09ms`、draw P95 `15.89ms`，GPU 单阶段已超过 25ms；
当前模拟器的 guest EGL 为 `emulation`，不能作为实体机帧率结论。完整数据和原始
日志见 `docs/android/evidence/performance/500-task-2026-11-18/`，需要在实体机
或稳定硬件加速环境重建基线。

## 4. 部署与限制

- 生产环境必须使用 HTTPS 反向代理，数据库不要暴露公网。
- `QINGHUI_SECRET_KEY` 必须是独立随机值，用于外部日历凭据加密；不再有全局 `QINGHUI_API_TOKEN`。
- 首次部署后立即注册自己的账号；不开放新用户时设置 `QINGHUI_ALLOW_REGISTRATION=false`。
- 当前没有邮箱验证、找回密码、2FA、设备会话列表、邀请和多人工作区 UI。
- 修改密码接口已实现，但当前 Android 设置页尚未提供修改密码入口。
- iOS 仍大量使用系统默认 `TabView`、`List`、`DatePicker` 和 SF Symbols；三端一致性迁移仍在进行。
- Android 当前仍把 Material 图标作为临时图标源；接入 iOS/鸿蒙前要导出为同一套 SVG，不能改用 SF Symbols/SymbolGlyph。
- 外部日历服务端日志不记录订阅 URL 查询参数、用户名、密码或日程正文。
- 从 0.11.x 升级会先把四个元数据表的单列主键迁移为 `(workspace_id, id)`，再启动服务；升级前仍应先备份数据库。
- 从旧 Python 服务迁移前必须先备份 MySQL；Go 服务会补齐 `schema_migrations` 和外部日历表，不自动回滚旧库。
- 当前外部日历是只读；不支持从清辉清单 RSVP、修改或删除远端日程。
- `MainActivity.kt` 已降至 1994 行；编辑器草稿状态和最终数据刷新接线仍是架构债。
- Release 仍使用本地 debug 签名；正式分发前应配置长期签名。
- Harmony 发布签名尚未完成；调试 HAP 只能通过 `hdc` 安装，免电脑安装需要
  AGC 发布证书、发布 Profile 和邀请测试，流程见
  `docs/harmony/RELEASE_SIGNING.md`。
- iOS 客户端未完成三端一致 UI；Harmony 的后台同步和 CalDAV 夹具已实现，
  真机安装已通过，但真机通知/代理提醒、Form Kit 30 分钟定时刷新、双账号 B
  卡片和厂商省电策略仍未复验。
- HarmonyOS 模拟器的代理提醒控制名额为 0（`1700002`），需在 AGC 申请代理提醒
  权限后在真机验收通知触发、完成和稍后动作；申请文案见
  `docs/harmony/AGENT_REMINDER_APPLICATION.md`。
- Harmony M7 的全链路 UI 自动脚本未稳定收敛；核心路径已手工走查和截图，
  但不能把整条脚本标为通过。
- Harmony M8 的整轮 UI 自动脚本仍偶发被 HDC 布局转储阻塞；分阶段设备断言、
  数据库迁移和截图已通过，完整单轮自动门禁尚不稳定。

## 5. 数据与安全

- 任务继续以 Android SQLite 为本地事实源；配置清辉服务器后 revision 同步为主链路。
- 外部订阅与日程保存在 Go 服务端和独立 Android 缓存库，不写入任务表。
- CalDAV/ICS 订阅 URL 与凭据在服务端加密保存；客户端请求中只在新增或修改订阅时提交一次密码。
- 登录会话令牌在 Android 使用 Keystore 加密保存；密码不落盘。
- 删除订阅会删除服务端缓存的子日历、日程和本机外部日历缓存，不修改远端日历。
