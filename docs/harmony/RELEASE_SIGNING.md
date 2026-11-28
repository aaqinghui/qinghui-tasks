# HarmonyOS 发布签名与免电脑安装

本文记录 HarmonyOS 客户端的发布签名流程和 AGC 邀请测试路径。
调试 HAP 只能在开发者模式下通过 `hdc` 安装；不连电脑安装必须走
AppGallery Connect 的邀请测试或正式上架。

## 1. 当前状态

- 应用包名：`com.qinghui.tasks`
- 当前调试包版本：`0.3.15 (20)`
- 调试 HAP：已使用用户华为调试证书和真机调试 Profile 签名、验签，
  仅适用于已登记 UDID 的设备。
- 发布 CSR：已生成，等待用户在 AGC 创建发布证书。
- Release 未签名 HAP：已构建，等待发布证书和发布 Profile 后签名。

## 2. 生成发布密钥和 CSR

发布私钥只保留在本机安全目录，不进入 Git、不上传聊天。

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
SIGN_DIR="$HOME/.qinghui-signing/release"
mkdir -p "$SIGN_DIR"
TOOL="$HOME/install/command-line-tools/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar"

PASS=$(openssl rand -hex 16)
printf '%s' "$PASS" > "$SIGN_DIR/password.txt"
chmod 600 "$SIGN_DIR/password.txt"

"$JAVA_HOME/bin/java" -jar "$TOOL" generate-keypair \
  -keyAlias qinghui_release \
  -keyPwd "$PASS" \
  -keyAlg ECC \
  -keySize NIST-P-256 \
  -keystoreFile "$SIGN_DIR/qinghui-release.p12" \
  -keystorePwd "$PASS"

"$JAVA_HOME/bin/java" -jar "$TOOL" generate-csr \
  -keyAlias qinghui_release \
  -keyPwd "$PASS" \
  -subject "C=CN,O=Qinghui,OU=Qinghui,CN=Qinghui Release" \
  -signAlg SHA256withECDSA \
  -keystoreFile "$SIGN_DIR/qinghui-release.p12" \
  -keystorePwd "$PASS" \
  -outFile "$SIGN_DIR/qinghui-release.csr"
```

CSR 只含公钥，可以上传 AGC。

## 3. 在 AGC 创建发布证书和 Profile

1. 打开 AppGallery Connect，进入“证书、APP ID 和 Profile”。
2. 在 APP ID 中确认或创建 `com.qinghui.tasks`，应用类型选择 HarmonyOS。
3. 在“证书”中新建“发布证书”，上传 `qinghui-release.csr`，下载 `.cer`。
4. 在“Profile”中新建“发布 Profile”，绑定 `com.qinghui.tasks`，选择刚创建的
   发布证书，下载 `.p7b`。
5. 只把 `.cer` 和 `.p7b` 发回给开发侧；不要发送 `qinghui-release.p12`
   或 `password.txt`。

## 4. 构建和签名 Release HAP

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export PATH="$JAVA_HOME/bin:$HOME/install/command-line-tools/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"

cd harmony
hvigorw --mode module \
  -p product=default \
  -p module=entry@default \
  -p buildMode=release \
  assembleHap --no-daemon
```

签名：

```bash
PASS=$(cat "$SIGN_DIR/password.txt")
"$JAVA_HOME/bin/java" -jar "$TOOL" sign-app \
  -mode localSign \
  -keyAlias qinghui_release \
  -keyPwd "$PASS" \
  -appCertFile "$SIGN_DIR/qinghui-release.cer" \
  -profileFile "$SIGN_DIR/qinghui-release.p7b" \
  -inFile harmony/entry/build/default/outputs/default/entry-default-unsigned.hap \
  -signAlg SHA256withECDSA \
  -keystoreFile "$SIGN_DIR/qinghui-release.p12" \
  -keystorePwd "$PASS" \
  -outFile "$SIGN_DIR/qinghui-release.hap" \
  -compatibleVersion 26 \
  -signCode 1
```

验签：

```bash
"$JAVA_HOME/bin/java" -jar "$TOOL" verify-app \
  -inFile "$SIGN_DIR/qinghui-release.hap" \
  -outCertChain "$SIGN_DIR/release-chain.cer" \
  -outProfile "$SIGN_DIR/release-profile.p7b"
```

## 5. AGC 邀请测试

1. 在 AGC “我的应用”中创建应用，包名使用 `com.qinghui.tasks`。
2. 在“分发 → 应用测试”中创建测试用户群，把自己的华为账号加入测试名单。
3. 在“应用版本管理”中创建版本，上架类型选择“邀请测试”。
4. 上传已签名的 release HAP，填写版本说明并提交审核。
5. 审核通过后生成邀请链接或邀请码；手机打开链接或应用市场输入邀请码即可安装，
   不需要电脑或 `hdc`。

## 6. 注意

- 调试 HAP 绑定 UDID，不能作为公开分发包。
- Release HAP 必须使用 AGC 发布的证书和 Profile，不能用调试证书替代。
- 发布证书、Profile 和私钥都有有效期；过期后需要重新签发。
- 正式上架前仍需完成真机通知、代理提醒、Form Kit 定时刷新和性能基线验收。
