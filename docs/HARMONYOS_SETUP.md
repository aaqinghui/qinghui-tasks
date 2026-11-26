# 清辉清单鸿蒙端 CLI 开发环境

本文记录 HarmonyOS 原生客户端的开发环境基线。代码编写、构建、安装、日志和自动化
全部使用命令行完成，不要求安装 DevEco Studio IDE。

## 1. 技术路线

- 技术路线：HarmonyOS 原生应用，使用 ArkTS、ArkUI 和 Stage 模型。
- 构建工具：HarmonyOS Command Line Tools、SDK、Hvigor、ohpm、hdc、Emulator。
- 运行验证：HarmonyOS 本地模拟器或 `hdc` 连接的真机。
- 代码编辑：Codex / AI Agent 直接修改工程文件和配置。
- “API 9 或 API 12”属于旧教程口径；新建工程使用当前稳定 SDK，
  再单独设置合理的最低兼容版本。
- 不采用 Flutter 或第三方 OpenHarmony 适配层。通知、小组件、后台任务、签名和
  真机调试都需要原生 HarmonyOS 能力。

这与当前 Android 工程的结构相同：

| Android CLI | HarmonyOS CLI |
| --- | --- |
| Android Command Line Tools | HarmonyOS Command Line Tools |
| Gradle wrapper | `hvigorw` |
| Gradle 依赖管理 | `ohpm` |
| `adb` | `hdc` |
| Android Emulator | HarmonyOS Emulator |
| APK / AAB | HAP / APP |

2026-11-17 的参考版本：

| 组件 | 版本 |
| --- | --- |
| HarmonyOS Command Line Tools | 26.0.0 Release（当前官方配套页为 26.0.0.821） |
| HarmonyOS SDK | 26.0.0 Release SDK |
| HarmonyOS Emulator | 26.0.0.400 |
| Hvigor | 6.26.4 |
| ohpm | 26.0.0.630 |
| Node.js | 24.14.1，随 Command Line Tools 提供 |
| JDK | 21 |
| 开发语言 | ArkTS |

版本号只作基线。最终以华为下载中心和工具自身输出的版本为准；
不要混用不同 API 版本的 SDK、Hvigor 和工程配置。

## 2. 首次安装前的 Mac 环境快照

下表保留初次配置时的状态。`harmony` 分支已具备 Stage 工程、API 26 构建及模拟器验收记录。复现现有工程请读该分支的 `docs/harmony/BUILD.md`。

当时的检查环境：Apple M4、16 GB 内存、macOS 26.5、arm64。

| 项目 | 当前状态 | 结论 |
| --- | --- | --- |
| macOS 与芯片 | macOS 26.5，Apple M4，arm64 | 支持当前 HarmonyOS 工具链 |
| 内存 | 16 GB | 足够运行 CLI、构建和单个模拟器 |
| 可用磁盘 | 约 6.4 GB | 可先安装 CLI，模拟器容量需要安装后实测 |
| JDK 21 | 已安装：`/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` | 可用，但默认 shell 仍是 JDK 17 |
| Node.js | 系统默认 22.22.2 | 不用于构建；使用工具链自带 Node.js |
| DevEco Studio | 未安装 | 不需要 |
| HarmonyOS Command Line Tools / SDK / 模拟器 | 未安装 | 待安装 |
| `ohpm` / `hvigorw` / `hdc` / `Emulator` | 当前不在 PATH | 安装后加入 PATH |
| 仓库鸿蒙工程 | 不存在 | 工具可用后创建 `harmony/` |

### 2.1 路径限制

Hvigor 6.26.9 的工程路径检查只接受 ASCII 字母、数字、短横线、下划线、点、
英文括号、空格和 `@`。工作树或工程目录包含中文时，`hvigorw assembleHap`
会在工程检查阶段直接失败：

```text
00306003 Specification Limit Violation
Invalid project path
```

这是工具链限制，不是工程配置错误。创建鸿蒙工程前先把工作树放在纯 ASCII
路径下，例如 `/Users/name/code/qinghui-harmony`；不要在中文目录中创建
`harmony/` 后再尝试绕过检查。Android 工作树不受此限制，但不要为了统一路径
移动正在使用的 Android worktree，除非同时更新所有任务和文档。

### 磁盘口径

官方系统要求页写的“100 GB 及以上”是完整 IDE、多个 SDK、模拟器、缓存和长期升级的
宽松容量建议，不是 CLI 安装包的硬性大小。

只使用 Command Line Tools 并使用真机时，磁盘需求会明显降低。加入本地模拟器后，
还需要镜像文件和模拟器可写数据，实际大小取决于所选系统版本。当前 6.4 GB 可以先下载
工具并实测；如果模拟器安装空间不足，再清理缓存或改用真机。

不能在没有确认内容时直接删除以下目录：

| 目录 | 本次检查占用 | 说明 |
| --- | ---: | --- |
| `~/.gradle` | 约 11 GB | Android 构建缓存，可重建，但下次构建会重新下载 |
| `~/.android` | 约 9.7 GB | 可能包含现有 Android AVD |
| `~/Library/Caches` | 约 8.3 GB | 多个应用缓存，需要逐项确认 |

## 3. 安装命令行工具

### 3.1 下载

1. 登录华为开发者联盟账号。
2. 打开 [DevEco Studio 下载页](https://developer.huawei.com/consumer/cn/deveco-studio/)。
3. 在下载列表中选择 `Command Line Tools`，不要下载完整 DevEco Studio。
4. 选择 macOS ARM64 / Apple Silicon 版本。
5. 下载完成后记录压缩包 SHA-256，并核对文件大小。

Command Line Tools 不需要 IDE，包含 HarmonyOS SDK、Hvigor、ohpm、hdc、Node.js
和命令行模拟器组件。

### 3.2 解压

建议把工具放在仓库外，例如：

```text
~/Library/Huawei/command-line-tools/
~/Library/Huawei/Sdk/
```

不要把 SDK、模拟器镜像或账号证书放进代码仓库。解压路径确定后，再根据实际目录设置
`DEVECO_SDK_HOME` 和 PATH，不要照搬旧教程中的 Windows 路径。

### 3.3 JDK 21

命令行构建使用 JDK 21：

```bash
export JAVA_HOME="/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
java -version
```

预期主版本为 21。不要把 JDK 21 强制设为所有项目默认值，Android 工程仍使用其固定
JDK 17。可以在鸿蒙项目的本地脚本、IDE Terminal 或 CI 环境中设置。

### 3.4 定位工具

解压后先确认实际可执行文件位置：

```bash
find "$HOME/Library/Huawei" -type f \
  \( -name ohpm -o -name hvigorw -o -name hdc -o -name Emulator \) \
  -print
```

确认后把包含工具的目录加入 PATH，并把 SDK 根目录设为：

```bash
export DEVECO_SDK_HOME="$HOME/Library/Huawei/Sdk"
```

具体目录以当前 Command Line Tools 文档和包内结构为准。不要把未确认的旧版路径写入
仓库脚本。

### 3.5 验证

```bash
ohpm --version
hvigorw --version
hdc version
Emulator -list-avds
```

四条命令都能执行后，CLI 环境才视为安装完成。

## 4. 创建工程

在仓库顶层新建 `harmony/`，使用官方 Empty Ability 模板或仓库内保存的最小模板。
AI 可以直接创建和维护以下结构：

```text
harmony/
├── AppScope/
│   └── app.json5
├── entry/
│   └── src/main/
│       ├── ets/
│       │   ├── entryability/EntryAbility.ets
│       │   └── pages/Index.ets
│       ├── module.json5
│       └── resources/
├── build-profile.json5
├── hvigorfile.ts
├── oh-package.json5
└── hvigorw
```

第一阶段配置：

| 配置项 | 选择 |
| --- | --- |
| Language | ArkTS |
| Model | Stage |
| Compile SDK | HarmonyOS 26.0.0 |
| Device | Phone |
| Bundle name | 先确认 AGC 可用后使用 `com.qinghui.tasks` |

`compatibleSdkVersion` 保持模板默认值。确认目标手机的系统 API 后再调整；
不要直接把最低兼容版本设为 26.0.0，否则旧设备无法安装。

工程建立后，AI 可以直接修改 ETS、资源、模块配置和构建脚本，不需要打开 IDE。

## 5. 模拟器

模拟器通过 Command Line Tools 自带的 `Emulator` 管理，不需要 DevEco Studio。

先查看可用镜像和设备：

```bash
Emulator -list-avds
```

安装一个手机模拟器镜像时，使用官方帮助确认当前可用参数：

```bash
Emulator --help
```

官方命令行模拟器文档给出的通用流程是：

```bash
Emulator -install \
  -deviceType phone \
  -osVersion "<工具支持的 HarmonyOS 版本>" \
  -imageRoot "$DEVECO_SDK_HOME" \
  -force

Emulator @<EmulatorName>
hdc list targets
```

不要把示例中的系统版本写死到脚本。不同 SDK 包支持的镜像版本不同，应以
`Emulator --help`、`-list-avds` 或官方 CLI 文档为准。

当前只规划一个 Phone 模拟器。不要预下载多个 API、平板、折叠屏和穿戴镜像。

## 6. 签名

模拟器和真机安装都需要已签名的 HAP。没有 IDE 时使用 AppGallery Connect 的
证书和 Profile，与工程 `build-profile.json5` 的 signingConfig 绑定。

要求：

- 调试签名和发布签名分开。
- `.p12`、`.cer`、`.p7b`、密码和真实设备标识不提交 Git。
- 签名文件放在仓库外，使用本机安全存储或 CI Secret。
- 模拟器调试优先使用本地调试签名；对外发布再使用正式 Profile。

## 7. 构建与安装

在 `harmony/` 目录执行：

```bash
./hvigorw clean --no-daemon
./hvigorw --mode module \
  -p product=default \
  -p module=entry@default \
  -p buildMode=debug \
  assembleHap --no-daemon
```

构建完成后，用 `hdc` 安装和启动：

```bash
hdc install -r <path-to-signed.hap>
hdc shell aa start -a EntryAbility -b com.qinghui.tasks
```

检查应用是否安装：

```bash
hdc shell bm dump -n com.qinghui.tasks
```

查看日志：

```bash
hdc shell hilog
```

UI 走查可以通过 `hdc` 截图、UI 自动化测试和真机操作完成，不依赖 IDE Previewer。
具体任务名和参数以工程生成的 `hvigorw --help` 及官方 Command Line Tools 文档为准。
HarmonyOS 产物是 HAP/APP，不是 Android APK。

## 8. 验收标准

- `ohpm --version`、`hvigorw --version`、`hdc version` 都能执行。
- `Emulator -list-avds` 能看到一个 Phone 模拟器。
- `hdc list targets` 能看到模拟器。
- 空工程能完成 Debug HAP 构建。
- HAP 能在模拟器安装并启动。
- `hdc shell bm dump -n com.qinghui.tasks` 能找到应用。
- `hdc shell hilog` 能看到应用日志。
- 工程不包含签名私钥、账号 Token 或本机 SDK 绝对路径。

## 9. 后续客户端分层

环境打通后，清辉鸿蒙端按以下顺序开发：

1. 基础框架：路由、主题 token、底部导航和统一错误状态。
2. 本地数据：RDB 任务、分类、项目和筛选器；接口 DTO 与本地模型分离。
3. 账号与同步：Bearer 会话、稳定设备 ID、revision pull/push、冲突处理。
4. 核心视图：任务、矩阵、日历和快速录入。
5. 系统能力：Notification Kit 提醒、Form Kit 小组件、后台同步。
6. Agent 联动：复用 Go 服务端 Agent API，不另建鸿蒙专用数据协议。

安全要求：

- 会话 Token 不写入源码、日志或普通明文偏好。
- 切换账号前先完成或拒绝未同步写入，再清理当前账号的本地数据和通知。
- 所有业务请求绑定当前会话的 workspace，不能恢复单用户全局 Token。
- 外部日历继续作为只读独立领域，不进入任务、矩阵或逾期统计。

## 10. 官方资料

- [DevEco Studio 与 Command Line Tools 下载](https://developer.huawei.com/consumer/cn/deveco-studio/)
- [HarmonyOS 开发套件版本清单](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion/)
- [Command Line Tools 获取与配置](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-commandline-get-V14/)
- [命令行构建应用](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/ide-command-line-building-app/)
- [命令行模拟器](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-emulator-commandline)
