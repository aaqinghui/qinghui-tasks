# ADR 0002：官方与 CPF Flutter 双发行物

- 状态：已接受
- 日期：2026-12-19

## 工具链

- Android/iOS：官方 Flutter 3.50.3、Dart 3.14.3、Xcode 27 SDK。
- HarmonyOS：CPF `3.44.9+ohos-1.0.0`，commit `fda3a43c32421c5cba9bcd5488b82903575e448d`、Dart 3.12.2、DevEco Command Line Tools 26、API 26。

直接依赖固定在共同可解析范围：Riverpod 3.2.1、go_router 17.0.1、flutter_svg 2.3.0、HTTP 1.7.0、sqlite3 2.9.4、SQLite libs 0.5.42 等。共享代码以 SDK 3.10 为语言底线，并连续在两套 SDK 上运行 analyze 和测试。

## 锁文件

两套 SDK 自己固定不同的传递依赖，例如 `intl` 分别是 0.20.3 / 0.20.2，测试工具也会有不同版本。因此提交的 `pubspec.lock` 由官方 Flutter 生成，`pubspec.lock.ohos` 由 CPF Flutter 生成。不能把这种差异误判为业务依赖漂移。

`scripts/check-toolchain.sh` 校验官方 SDK 版本。`scripts/check-ohos.sh` 校验 CPF 标签和
commit，切换到 `pubspec.lock.ohos` 后使用 `--enforce-lockfile` 解析，结束后恢复默认
锁文件。新增直接依赖必须同时在两套 SDK 上解析成功，并重新生成两份锁文件。

## 结论

不直接依赖仅出现在较新 SDK 的 API，例如 `material_ui` 包。继续使用可被两套 SDK 解析的 Flutter Material 3 API。
