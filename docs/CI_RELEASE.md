# GitHub Actions 正式构建

当前自动构建覆盖 CLI、Skill 和 Android 正式包；HarmonyOS 需要装有 DevEco Studio
和 HarmonyOS SDK 的 self-hosted macOS runner，暂未接入。

## 触发方式

- Pull Request：运行 CLI 测试、Android 单测/Lint/Debug 构建。
- push `main`：运行同一组检查；配置 Android 签名 Secrets 后构建 `assembleRelease` 正式 APK。
- tag `vX.Y.Z`：构建并发布 Android 正式 APK。
- tag `qinghui-cli-vX.Y.Z`：构建并发布 CLI 与 Skill。
- `workflow_dispatch`：手动触发同一套构建。

正式 Android 包使用 `com.qinghui.tasks`；`com.qinghui.tasks.trial` 只保留给本地调试，
不再作为自动构建产物。

## Android 签名 Secrets

在仓库 `Settings -> Secrets and variables -> Actions` 添加：

| Secret | 值 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | `qinghui-release.jks` 的 Base64 文本 |
| `ANDROID_KEYSTORE_PASSWORD` | keystore 密码 |
| `ANDROID_KEY_ALIAS` | `qinghui-release` |
| `ANDROID_KEY_PASSWORD` | key 密码（当前与 keystore 密码相同） |

本机正式签名材料默认放在：

```text
~/.qinghui-signing/android/release/
```

该目录包含 keystore、密码、Base64 文本和证书指纹。**不要提交到 Git，也不要通过聊天发送密码。**
至少备份到两个离线或加密的安全位置。

当前正式签名证书 SHA-256：
`75:C8:8E:83:18:DE:8E:84:1E:35:8C:8C:74:49:CA:D9:78:E9:F3:B7:DB:EE:29:2E:25:80:57:F9:67:ED:0E:46`

使用已登录的 `gh` 可以直接上传：

```bash
SIGN_DIR="$HOME/.qinghui-signing/android/release"
gh secret set ANDROID_KEYSTORE_BASE64 \
  --repo aaqinghui/qinghui-tasks < "$SIGN_DIR/qinghui-release.jks.b64"
gh secret set ANDROID_KEYSTORE_PASSWORD \
  --repo aaqinghui/qinghui-tasks < "$SIGN_DIR/password.txt"
gh secret set ANDROID_KEY_ALIAS \
  --repo aaqinghui/qinghui-tasks --body qinghui-release
gh secret set ANDROID_KEY_PASSWORD \
  --repo aaqinghui/qinghui-tasks < "$SIGN_DIR/password.txt"
```

未配置 `ANDROID_KEYSTORE_BASE64` 时，push `main` 只构建 Debug；发布 `vX.Y.Z` tag 会失败，
避免产出未签名的正式包。

## 本地构建

Gradle 默认从 `~/.qinghui-signing/android/release/qinghui-release.jks` 读取正式签名，
同目录没有 `password.txt` 时再读环境变量：

```bash
export QH_ANDROID_KEYSTORE_PATH=/path/to/qinghui-release.jks
export QH_ANDROID_KEYSTORE_PASSWORD='...'
export QH_ANDROID_KEY_ALIAS=qinghui-release
export QH_ANDROID_KEY_PASSWORD='...'

./gradlew :app:assembleRelease
```

正式 APK 输出为 `app/build/outputs/apk/release/app-release.apk`，包名 `com.qinghui.tasks`。
本地试用构建仍可使用 `:app:assembleTrial`，它使用 debug 签名，不能作为正式升级包。
