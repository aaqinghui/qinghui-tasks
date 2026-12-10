# 清辉清单鸿蒙端开发调研

调研日期：2026-11-17。目标平台为 HarmonyOS NEXT / HarmonyOS 6 及以上，
开发语言为 ArkTS，UI 使用 ArkUI 声明式开发。

> 当前实现（2026-12-10）：本文开头的 SDK/运行时调研保留为历史资料。现已接入五个主分区、
> 清辉助手（隐藏 ArkWeb + Pi Runtime，`AgentRuntimeHost.ets`）、Qh Markdown、农历和
> S3 自动同步。当前实现入口见 `docs/harmony/ARCHITECTURE.md`、`docs/harmony/COMPONENTS.md`、
> `docs/AGENT_PAGE_UX.md` 和 `docs/adr/0003-agent-page-architecture.md`。

## 1. 结论

鸿蒙端适合用 **Stage 模型 + ArkTS + ArkUI** 重新实现客户端，不建议尝试复用
Kotlin/Compose 或 SwiftUI 源码。可以复用的是协议、领域规则和测试数据：

- `docs/API.md` 的 HTTP API、会话鉴权和 revision 同步；
- `docs/DATA_MODEL.md` 的任务、重复、提醒和元数据语义；
- Android/iOS 已有的备份 JSON、S3 兼容格式和冲突处理思路。

当前客户端使用系统内置 Kit 和项目的 ArkUI 组件。完整版月历复用 `QhCalendarMonthGrid`，共享行高和展开进度。初期技术选型保留作背景，新页面从[组件选用指南](UI_BUILD_GUIDE.md)和 `docs/harmony/COMPONENTS.md` 查实际调用。

## 2. 工具链版本

华为当前版本对应关系以官方版本总览为准：

| 项目 | 推荐值 | 说明 |
| --- | --- | --- |
| DevEco Studio | `26.0.0 Release (26.0.0.865)` 或更新稳定版 | 2026-10-31 发布的 26.0.0 Patch；不要用 Beta 作为日常基线 |
| HarmonyOS SDK | `26.0.0 Release (API 26)` | 新工程按 DevEco 生成模板选择对应 Release SDK |
| 开发语言 | ArkTS | 严格类型、声明式 UI；新代码优先状态管理 V2 |
| 最小兼容 | API 12 起评估 | `@ComponentV2` 等新能力从 API 12 开始；具体以模板 `compatibleSdkVersion` 为准 |
| 目标设备 | 手机/平板 | 首版不做车机、穿戴和 2in1 专用布局 |

如果用户设备是较老的 HarmonyOS 版本，应在 DevEco 中把 `compatibleSdkVersion`
下调到设备支持的 API，并对新 API 做版本判断。不要在未验证设备上前提“全版本兼容”。

官方入口：

- 版本总览：https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion/
- 26.0.0 发布说明：https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-2600/

## 3. 工程结构

建议在仓库新增独立目录 `harmony/`，使用一个 `entry` HAP 起步；等同步、卡片和
后台任务稳定后再拆 HSP 模块。

```text
harmony/
  AppScope/
    app.json5                 # bundleName、版本号、图标
  entry/
    src/main/
      module.json5            # UIAbility、权限、设备类型
      ets/
        entryability/
        pages/
          Index.ets
        ui/
          shell/              # Navigation、底栏、侧栏
          tasks/              # 今天、收集箱、清单、编辑器
          calendar/           # 月/周/三日/日视图
          matrix/             # 四象限
          settings/           # 账号、同步、主题
        domain/
          model/              # Task、Project、Category、Repeat
          repeat/             # 重复规则投影与实例覆盖
        data/
          local/              # RelationalStore DAO
          remote/             # NetworkKit HTTP、DTO
          sync/               # revision pull/push、冲突
        platform/
          auth/               # Asset Store / HUKS 会话
          reminders/          # 代理提醒
          widget/             # FormKit 卡片
      resources/
  build-profile.json5
  oh-package.json5
  hvigorfile.ts
```

关键配置文件：

- `AppScope/app.json5`：应用级 `bundleName`、版本、厂商信息；
- `entry/src/main/module.json5`：UIAbility、权限、设备类型；
- `build-profile.json5`：签名、产品、SDK 版本；
- `oh-package.json5`：依赖和 `devDependencies`；
- `hvigorfile.ts`：构建任务。

Stage 模型工程结构参考：
https://developer.huawei.com/consumer/cn/doc/harmonyos-guides-V5/ide-project-structure-V5/

## 4. UI 与组件

### 导航和信息架构

- 根页面使用 `Navigation`，子页面用 `NavDestination`，由 `NavPathStack` 管理
  返回栈；这是 API 10 以后推荐的页面路由方式。
- `Index.activeSection` 同时驱动保留的主分区、`QhBottomBar` 高亮和读屏状态。底栏响应点击。横滑由相应内容接管，例如任务页的 `QhDrawerHost`、日历的翻页组件。
- 侧栏在手机上用自定义抽屉/覆盖层；大屏再考虑 `Navigation` 的 Split 模式或
  `SideBarContainer`。

官方导航文档：
https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/arkts-navigation-architecture

### 可作为底层的 ArkUI 组件

任务编辑器、列表和日历需要的底层能力都包含在 ArkUI 内置组件中：

- 容器/布局：`Column`、`Row`、`Stack`、`Flex`、`Scroll`、`List`、`ListItem`、
  `Grid`、`GridItem`、`Swiper`、`Tabs`；
- 输入：`TextInput`、`TextArea`、`Search`、`Checkbox`、`Toggle`、`Select`；
- 日期时间：`DatePicker`、`TimePicker`、`TextPicker`；
- 操作反馈：`Button`、`AlertDialog`、`bindSheet`、`Toast`、`Badge`；
- 视觉：`SymbolGlyph`/系统图标、`Image`、`Divider`、`Progress`。

组件总表可从官方组件参考进入：
https://developer.huawei.com/consumer/cn/doc/harmonyos-references-V2/ts-components-summary-0000001478181369-V2/

但品牌界面不能直接使用这些组件的默认皮肤。鸿蒙端必须按
`docs/CROSS_PLATFORM_UI.md` 实现项目自有 `Qh*` 组件，ArkUI 组件只负责布局、
输入、滚动、手势和无障碍；具体尺寸、颜色、圆角和状态读取 `design/tokens.json`。

### 月历实现策略

HarmonyOS 没有与 Android 完全等价的“成品月历控件”。建议：

1. 用 `Grid.columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')` 绘制 7 列日期格；
2. 每格内部用 `Column` 放日期和最多 N 条任务，超出按设置截断；
3. 月切换用 `Swiper` 或自定义横向手势 + 位移动画；
4. 点击日期展开当天任务时，使用同一页内的可折叠区域，不让页面重新创建；
5. 任务重复实例只做**查询窗口内的动态投影**，不预生成未来数百周任务。

这与现有 Android 的行为一致，也避免把重复规则实现成大量数据库行。

### 状态管理

新代码使用 ArkUI 状态管理 V2：

- `@ComponentV2` 定义新组件；
- `@Local` 管理组件内部状态；
- `@Param` 接收父组件输入；
- `@Event` 向外发送事件；
- `@ObservedV2` / `@Trace` 管理可观察数据对象；
- 用 `@Computed` 派生筛选结果，避免在 build 中做重计算。

V1 到 V2 的迁移和约束以官方指南为准：
https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-v1-v2-migration

不要把 Android 的 ViewModel/Compose 状态机原样翻译成 V1 装饰器；新工程直接用 V2。

## 5. 网络、存储和账号

### HTTP

使用系统 `@kit.NetworkKit` 的 `http.createHttp()`：

```ts
import { http } from '@kit.NetworkKit';

const request = http.createHttp();
const response = await request.request(url, {
  method: http.RequestMethod.POST,
  header: {
    'Content-Type': 'application/json',
    'Authorization': `Bearer ${sessionToken}`,
    'X-Device-Id': deviceId,
  },
  extraData: JSON.stringify(body),
  connectTimeout: 15000,
  readTimeout: 30000,
});
```

约束：

- 每个 `HttpRequest` 对应一个请求任务，不要跨并发请求复用；
- 只信任 HTTPS；开发环境需要 HTTP 时单独开关；
- 401 清除本机会话并进入登录态，不要把 token 写日志；
- 端口、路径和 DTO 必须与 `docs/API.md` 一致。

HTTP 指南：
https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/http-request/

### 本地数据库

任务、检查项、提醒和同步 outbox 使用 `RelationalStore`，不要用一个大 JSON 文件
作为本地事实源。它支持关系型 CRUD、事务、加密、备份和变更订阅。

建议表：

- `tasks`：与 Android `TaskDatabase` 同义，保留 `version`、`dirty`、tombstone；
- `checklist_items`、`reminders`、`repeat_instances`；
- `projects`、`categories`、`folders`、`saved_filters`、`kanban_columns`；
- `sync_state`：revision、上次同步时间、失败原因。

数据管理总览：
https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/data-mgmt-overview/

`Preferences` 只保存主题、字号、底栏顺序、自动同步开关等轻量偏好，不保存密码。

### 会话令牌

登录会话属于高敏感短数据，优先使用 **Asset Store Kit** 保存；需要自行加解密时使用
**HUKS**（HarmonyOS Universal KeyStore）。不要把 token 放进明文 Preferences 或日志。

- HUKS 简介：https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/huks-overview/
- 关键资产保护建议：https://developer.huawei.com/consumer/cn/doc/best-practices-V5/bpta-app-asset-protection-design-V5/

账号模型继续沿用服务端：

- 首个注册账号接管默认工作区；
- 后续账号进入独立工作区；
- 切换账号前先尝试同步，成功后清理旧账号任务、提醒和缓存；同步失败时先保留数据，
  再由用户明确确认是否清空旧账号数据并继续切换或退出；
- 修改密码后服务端撤销全部旧会话。

## 6. 提醒、后台任务和桌面卡片

### 代理提醒

任务提醒不应依赖应用进程常驻。HarmonyOS 提供
`reminderAgentManager`（后台代理提醒），支持倒计时、日历和闹钟类型；应用被冻结或
退出后，系统可代理弹出提醒。

需要：

- `ohos.permission.PUBLISH_AGENT_REMINDER` 权限；
- 先请求通知展示权限；
- 处理 `1700001`（通知未开启）和 `1700002`（提醒数量超限）；
- 在用户修改任务日期、完成、删除或切换账号时取消/重建对应提醒。

官方 API：
https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-reminderagentmanager/

代理提醒有系统管控和数量限制，不能把它当成无限量本地闹钟；实现时要做去重和失败回退。

### 后台同步

需要“网络恢复后稍后同步”时，用 `WorkSchedulerExtensionAbility`（延迟任务），不要
申请长时任务只为同步。延迟任务由系统根据网络、电量、内存和用户习惯统一调度，
不保证精确执行时间；应用前台、回到前台和用户手动操作仍应主动同步。

延迟任务文档：
https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/work-scheduler

### 桌面卡片

使用 Form Kit 的 ArkTS 卡片：

- `FormExtensionAbility` 提供卡片数据；
- `form_config.json` 配置尺寸和刷新；
- 卡片布局是独立 ArkTS 页面，不等同于普通应用页面；
- 首版建议做“今日任务只读列表 + 点击打开应用”，快速新增可在后续版本评估。

Form Kit 概览：
https://developer.huawei.com/consumer/cn/doc/harmonyos-guides-V13/formkit-overview-V13/

## 7. 组件库和第三方依赖

官方包管理器是 `ohpm`，依赖写入 `oh-package.json5`，使用：

```bash
ohpm install
ohpm info <package>
```

OHPM 安装文档：
https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-ohpm-install/

可选生态：

- 官方/开放原子 TPC 资源：https://gitee.com/openharmony-tpc/tpc_resource
- IBest-UI V2（支持状态管理 V2 的通用 UI 组件库）：
  https://github.com/ibestservices/ibest-ui-v2

建议：

1. **首版不引入通用 UI 框架**，使用 ArkUI 内置组件保持包体和行为可控；
2. 需要复杂表单、弹层或图标时，先查 OHPM 的 API 兼容版本，再锁定版本；
3. 不引入依赖 DOM、Node.js 或动态 JS 的库；
4. 日期计算、重复规则和同步合并优先用纯 ArkTS 实现并写 Hypium 测试，
   不把核心数据语义交给第三方 UI 库；
5. 第三方库必须记录来源、许可证、API 版本和是否支持状态管理 V2。

## 8. 测试、签名和运行

### 测试

- 逻辑测试使用 Hypium/JsUnit，放在 `entry/src/test`；
- 设备和 UI 测试放在 `entry/src/ohosTest`，使用 UiTest；
- 重点覆盖：日期/时区、重复投影、完成和跳过、同步幂等、401 清除会话、账号切换；
- 先跑 Local Test，再用模拟器/真机跑 Instrument Test。

测试指南：
https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/unittest-guidelines/

### 签名

HarmonyOS 安装 HAP 必须签名。调试阶段在 DevEco Studio 配置：

- `.p12` 密钥库；
- AppGallery Connect 申请的调试 `.cer` 证书；
- 绑定包名和调试设备 UDID 的 `.p7b` Profile。

签名文件不要提交到 Git，也不要发给其他人。发布证书和调试证书不能混用。

签名文档：
https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/ide-signing-manual/

### 本地运行

安装 DevEco Studio 后：

1. 创建 `Empty Ability` 工程，语言选 ArkTS，模型选 Stage；
2. 配置 SDK 26.0.0 Release 和调试签名；
3. 启动模拟器或连接真机，执行 `hdc list targets` 确认设备；
4. 用 DevEco Studio 运行，或先用 `hvigorw --help` 查看当前工程可用的构建任务；
5. 安装后在设备上验证状态栏、安全区、返回栈、通知权限和横竖屏。

`hdc`、`hvigorw` 和任务名会随 DevEco 版本变化，实际命令以本机生成工程为准，
不要从 Android 的 Gradle/ADB 习惯直接套用。

## 9. 分阶段实现建议

### P0：环境与骨架

- DevEco 工程、包名、签名、模拟器/真机；
- Navigation + 三个主 Tab + 设置入口；
- 主题、字号、安全区和基础任务列表静态页面。

验收：能安装、启动、切换 Tab、返回，不崩溃。

### P1：本地任务闭环

- RelationalStore 表结构、任务 CRUD；
- 今天/收集箱/清单/搜索；
- 任务编辑器、检查清单、标签、优先级；
- 本地提醒和通知权限。

验收：断网也能新增、编辑、完成、删除和提醒。

### P2：账号与 HTTP 同步

- 登录/注册/退出、Asset Store 保存会话；
- `/v1/me`、metadata、tasks、sync pull/push；
- revision、mutationId、409 冲突和 tombstone；
- 账号切换清理本地数据。

验收：两个模拟器账号互不可见；断网恢复后只同步一次。

### P3：日历、矩阵和卡片

- 月/周/三日/日视图；
- 重复任务动态投影；
- 矩阵四象限；
- Form Kit 今日任务卡片。

验收：500 条任务下列表滚动和日期切换可接受；不预生成未来数百周实例。

### P4：发布质量

- UiTest、Hypium 核心测试、性能基线；
- 真机通知、后台同步、卡片和账号切换；
- 发布签名、隐私说明、崩溃/日志关闭；
- 与 Android/CLI 交叉同步验收。

## 10. 主要风险

- ArkUI API 和 DevEco 版本迭代快，必须锁定 SDK 与 `ohpm` 版本；
- 代理提醒受系统管控，数量/频率不能按 Android AlarmManager 假设；
- 后台同步是延迟调度，不保证准时；
- Form Kit 卡片能力与普通页面不同，不能直接复用编辑器；
- 模拟器对通知、代理提醒、卡片和后台调度的支持可能不完整，关键能力必须最终在真机验收；
- HarmonyOS 真机/签名依赖华为开发者账号，环境未就绪时不能声称可交付；
- 复杂日历和拖拽交互需要自绘和性能测试，不能只依赖现成组件。
