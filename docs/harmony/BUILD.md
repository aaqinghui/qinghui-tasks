# 清辉清单 HarmonyOS 构建与签名

## 1. 环境

工程使用纯 ASCII 工作树路径。Hvigor 6.26.9 会拒绝包含中文的工程路径，
这是工具链限制，不应通过复制到临时目录来规避。

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export PATH="$HOME/install/command-line-tools/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"
hdc list targets
```

目标模拟器默认按 `127.0.0.1:5555` 使用，不能操作 Android 的 `emulator-5554`。

## 2. build-profile 与签名关系

`harmony/build-profile.json5` 保持 `signingConfigs: []`，因此：

- `hvigorw assembleHap` 只生成 `entry-default-unsigned.hap`；
- Hvigor 会提示 `No signingConfigs profile is configured`，这是预期行为；
- 私钥路径、证书密码、本机 UDID 不写入 `build-profile.json5`，也不提交 Git。

正式工作树使用 `scripts/build-sign-install.sh` 在构建后独立签名：

1. 读取 SDK 自带的 OpenHarmony 调试证书模板；
2. 写入当前模拟器 UDID，生成 debug Profile；
3. 用 `hap-sign-tool.jar sign-profile` 签名 Profile；
4. 用 `hap-sign-tool.jar sign-app` 签名 HAP；
5. 用 `verify-app` 验签；
6. 通过 `hdc install -r` 安装并启动 `EntryAbility`。

签名中间文件写入 `harmony/build/debug-signing/`，该目录被 `.gitignore` 忽略。
不要提交 `.p12`、`.cer`、`.p7b`、明文密码或模拟器数据。

当前脚本使用 OpenHarmony SDK 通用调试证书，只适用于本地模拟器/调试环境。
真机或对外分发必须替换为 AppGallery Connect 的真实应用证书和 Profile，
并把签名材料保存在 CI Secret 或本机安全存储中。

## 3. 构建安装

推荐直接执行：

```bash
cd harmony
./scripts/build-sign-install.sh
```

等价的手工步骤：

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export PATH="$JAVA_HOME/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"

cd harmony
hvigorw --mode module \
  -p product=default \
  -p module=entry@default \
  -p buildMode=debug \
  assembleHap --no-daemon
```

签名和安装命令由脚本封装；手工复现时必须使用当前模拟器 UDID 重新生成
debug Profile，不能复用其他设备或用户的 Profile。

启动：

```bash
hdc -t 127.0.0.1:5555 install -r \
  harmony/build/debug-signing/entry-default-signed.hap
hdc -t 127.0.0.1:5555 shell aa start \
  -a EntryAbility -b com.qinghui.tasks
```

日志：

```bash
hdc -t 127.0.0.1:5555 shell hilog -x -T Qinghui
```

预期日志包含 `EntryAbility created` 和 `Qh Gallery loaded`。

## 4. 静态检查

```bash
cd harmony
node scripts/check-gallery.mjs
bash -n scripts/build-sign-install.sh
```

检查项：

- `GalleryData.ets` 包含共享固定文案；
- 主题文件包含共享语义颜色；
- 主题文件以外的 ETS 没有裸颜色；
- 签名脚本本身没有 shell 语法错误。

## 5. 已知限制

- 手势导航条区域由系统窗口绘制，应用无法保证深色模式下该区域颜色；
- Debug HAP 使用 OpenHarmony 通用证书，不能作为正式发布包；
- 当前没有本地 `hvigorw` wrapper，使用 Command Line Tools 提供的全局 `hvigorw`；
- HAP 和签名产物均不进入 Git，只提交构建脚本、源码和验收截图。
