# 清辉清单鸿蒙端开发环境

本文记录 HarmonyOS 原生客户端的开发环境基线。目标是使用 ArkTS + ArkUI 开发
Stage 模型应用，为后续通知、小组件、本地数据库和清辉服务器同步提供原生能力。

## 1. 当前结论

- 技术路线：HarmonyOS 原生应用，使用 ArkTS、ArkUI 和 Stage 模型。
- 推荐工具链：DevEco Studio 26.0.0 Release，HarmonyOS SDK API 26.0.0 Release。
- 不建议主开发使用 26.0.1 Beta1；它只用于提前验证 26.0.1 新特性。
- 不建议首版采用 Flutter 或第三方 OpenHarmony 适配层。通知、小组件、后台任务、
  签名和真机调试都需要原生 HarmonyOS 能力。
- 清辉 Go 服务端不需要为本阶段改动。客户端完成空工程后，再按 `/v1` 接入登录和同步。

2026-11-17 的官方版本配套如下：

| 组件 | 推荐版本 |
| --- | --- |
| DevEco Studio | 26.0.0 Release（当前补丁 26.0.0.865，以下载中心为准） |
| HarmonyOS SDK | 26.0.0 Release SDK |
| HarmonyOS Emulator | 26.0.0.402 |
| Hvigor | 6.26.9 |
| ohpm | 26.0.0.630 |
| Node.js | 24.14.1，随 DevEco Studio / Command Line Tools 提供 |
| JDK | 21 |
| 开发语言 | ArkTS |

不要单独全局安装一套 `ohpm`、`hvigor` 或 Node.js 去覆盖 DevEco Studio 自带工具。
IDE 内构建应优先使用 IDE 的终端和其内置工具链。

## 2. 当前 Mac 检查结果

检查环境：Apple M4、16 GB 内存、macOS 26.5、arm64。

| 项目 | 当前状态 | 结论 |
| --- | --- | --- |
| macOS 与芯片 | macOS 26.5，Apple M4，arm64 | 满足当前 DevEco Studio 要求 |
| 内存 | 16 GB | 满足官方推荐配置 |
| 可用磁盘 | 约 6.4 GB | 不满足安装要求 |
| JDK 21 | 已安装：`/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` | 可用，但默认 shell 仍是 JDK 17 |
| Node.js | 系统默认 22.22.2 | 不影响 IDE；IDE 自带 Node.js 24.14.1 |
| DevEco Studio | 未安装 | 待安装 |
| HarmonyOS SDK / 模拟器 | 未安装 | 待配置 |
| `ohpm` / `hvigorw` / `hdc` | 当前不在 PATH | 安装 IDE 后使用内置工具 |
| 仓库鸿蒙工程 | 不存在 | 下一步创建 `harmony/` 工程 |

### 磁盘是当前阻塞项

华为官方页面给出的 DevEco Studio 运行要求是硬盘 100 GB 及以上。当前系统盘只剩约
6.4 GB，不能直接安装 IDE、SDK、模拟器镜像和构建缓存。

安装前至少应先释放 30–50 GB；官方推荐预留 100 GB。以下目录只是本次检查发现的占用项，
不能在未确认内容时直接删除：

| 目录 | 当前占用 | 说明 |
| --- | ---: | --- |
| `~/.gradle` | 11 GB | Android 依赖和构建缓存，可重建，但下次构建会重新下载 |
| `~/.android` | 9.7 GB | 可能包含 AVD 镜像；删除前确认是否还需要 Android 模拟器 |
| `~/Library/Caches` | 8.3 GB | 多个应用缓存，需要逐项确认 |

如果本机空间长期不足，应优先把 Android AVD、下载缓存或鸿蒙 SDK/模拟器规划到外置
SSD，而不是反复清理系统盘。

## 3. 安装步骤

### 3.1 下载 DevEco Studio

1. 登录华为开发者联盟账号。
2. 打开 [DevEco Studio 产品页](https://developer.huawei.com/consumer/cn/deveco-studio/)。
3. 下载 macOS ARM64 版本，不要下载 x86 版本。
4. 将 `DevEco-Studio.app` 放入 `/Applications`。
5. 首次启动时允许其安装必要的系统组件，并在
   `DevEco Studio > About DevEco Studio` 中确认版本为 26.0.0 Release。

### 3.2 安装 SDK

首次启动后打开 SDK Manager：

1. 安装 HarmonyOS 26.0.0 Release SDK。
2. 安装 ArkTS、ArkUI、预览器和构建工具组件。
3. 接受许可协议，等待 SDK 校验完成。
4. 在 `Help > About HarmonyOS SDK` 确认 SDK 与 IDE 是配套版本。
5. 不要在第一个工程里同时混用 API 22、API 24 和 API 26 构建插件。

### 3.3 配置 JDK 21

DevEco Studio 可以使用内置 JDK。使用命令行或独立 Command Line Tools 时推荐 JDK 21：

```bash
export JAVA_HOME="/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
java -version
```

预期主版本为 21。不要为了鸿蒙工程覆盖 Android 工程固定的 JDK 17；应在项目级脚本、
IDE Terminal 配置或 CI 环境中设置 `JAVA_HOME`。

### 3.4 创建第一个工程

在仓库中新建独立目录 `harmony/`，建议使用以下模板：

| 配置项 | 选择 |
| --- | --- |
| Template | Application / Empty Ability |
| Language | ArkTS |
| Model | Stage |
| Compile SDK | HarmonyOS 26.0.0 |
| Device | Phone |
| Bundle name | 先确认 AGC 可用后使用 `com.qinghui.tasks` |

第一阶段的 `compatibleSdkVersion` 保持 DevEco Studio 模板默认值。确认目标手机的系统
API 后再调整；不要直接把最低兼容版本设为 26.0.0，否则旧设备无法安装。

生成后的核心目录应为：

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

不要在仓库根目录生成新的 HarmonyOS 工程，也不要覆盖现有 Android、iOS、Go 服务端
和 `prototype/`。

### 3.5 创建模拟器

1. 打开 `Tools > Device Manager`。
2. 安装一个 Phone 系统镜像。
3. 创建一个本地模拟器并启动。
4. 在 Device Manager 中确认设备在线。
5. 运行 `Empty Ability`，确认可以在模拟器中看到 Hello World。

### 3.6 真机调试

1. 在手机设置中连续点击版本号开启开发者模式。
2. 打开 USB 调试和“仅充电时允许调试”等必要开关。
3. USB 连接 Mac，并在手机上允许调试授权。
4. 在 DevEco Studio 中选择真机运行。
5. 使用 `hdc list targets` 确认设备可见。

如果 `hdc` 不在 PATH，先使用 DevEco Studio 内置终端；安装完成后再从 SDK 的
`toolchains` 目录定位，不要把当前未知路径硬编码到脚本。

### 3.7 签名

调试构建使用 DevEco Studio 的自动签名：

1. 登录华为开发者账号。
2. 打开 `File > Project Structure > Signing Configs`。
3. 启用自动生成签名。
4. 连接真机，确认 Debug HAP 可以安装。

正式发布需要 AppGallery Connect 中的应用、证书和 Profile。不要在仓库提交
`.p12`、`.cer`、`.p7b`、密码或真实设备标识。

## 4. 构建与验证

IDE 内验证顺序：

1. `Build > Clean Project`
2. `Build > Build Hap(s)/APP(s)`
3. 模拟器安装运行
4. 真机安装运行
5. 检查 Debug HAP 产物和签名

使用项目自带 wrapper 的命令行构建可以写成：

```bash
cd harmony
./hvigorw clean --no-daemon
./hvigorw --mode module \
  -p product=default \
  -p module=entry@default \
  -p buildMode=debug \
  assembleHap --no-daemon
```

实际任务名和参数以当前工程生成的 `hvigorw --help` 及官方 Command Line Tools 文档为准。
HarmonyOS 产物是 HAP/APP，不是 Android APK。

环境验收必须同时满足：

- `About DevEco Studio` 显示 26.0.0 Release 或明确的后续稳定版。
- `About HarmonyOS SDK` 显示 API 26.0.0 Release。
- 命令行终端中的 JDK 为 21。
- `hdc list targets` 能看到模拟器或真机。
- 空工程能完成 Debug HAP 构建。
- 模拟器和至少一台目标真机能启动同一个 HAP。
- 工程不包含签名私钥、账号 Token 或本机 SDK 绝对路径。

## 5. 后续客户端分层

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

## 6. 官方资料

- [DevEco Studio 产品与系统要求](https://developer.huawei.com/consumer/cn/deveco-studio/)
- [HarmonyOS 开发套件版本清单](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion/)
- [DevEco Studio 26.0.0 组件配套关系](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/deveco-studio-new-features-2600/)
- [命令行构建与 JDK 要求](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/ide-command-line-building-app/)
