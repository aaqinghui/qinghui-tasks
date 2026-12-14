# GitHub Actions 正式构建

自动构建覆盖服务端、同步契约、助手运行时、CLI、Skill 和 Android；HarmonyOS 需要装有 DevEco Studio
和 HarmonyOS SDK 的 self-hosted macOS runner，暂未接入。

## 触发方式

- Pull Request：运行服务端 Go 测试与 vet、同步契约、共享规则与 SQLite 回执检查、助手工具目录与双端内置产物比对、CLI 测试、Android 单测/Lint/Debug 构建，不产出发布包。
- push `main` / `release/**`：只运行同一组验证，不产出正式 APK 或 CLI/Skill 归档。
- tag `vX.Y.Z`：构建 Android 正式 APK，并把当前最新 `qinghui-cli-vX.Y.Z` 的 CLI/Skill
  一起放进同一个 GitHub Release。
- tag `qinghui-cli-vX.Y.Z`：通过服务端与助手检查后构建并发布 CLI 与 Skill。
- `workflow_dispatch`：手动触发验证；只有 tag 才产出发布包。

正式 Android 包使用 `com.qinghui.tasks`；`com.qinghui.tasks.trial` 只保留给本地调试，
不再作为自动构建产物。

应用 tag 发布前，CLI 和 Skill 必须与最新 `qinghui-cli-vX.Y.Z` 完全一致；如果
`tools/qinghui-cli/` 或 `.agents/skills/qinghui-tasks/` 有变化，先发布新的 CLI tag，
否则应用发布 workflow 会直接失败，避免把未发布内容标成旧 CLI 版本。

每个 tag 必须提交对应的更新日志文件：

- 应用：`docs/releases/vX.Y.Z.md`
- CLI：`docs/releases/qinghui-cli-vX.Y.Z.md`

文件缺失时 workflow 不会创建 Release。更新日志格式和 AI 发版步骤见
[RELEASING.md](RELEASING.md)。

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
