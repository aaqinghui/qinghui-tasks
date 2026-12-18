# ADR 0004：iOS 固定使用 CocoaPods 构建插件

- 状态：已接受
- 日期：2026-12-19

## 背景

Flutter 3.50 的 Swift Package Manager 构建在官方与 CPF 依赖锁切换后保留了指向前一版 `shared_preferences_foundation` 包产品的缓存，模拟器构建报缺失 package product。CocoaPods 能按当前锁文件重新生成完整插件接线。

## 决策

iOS 使用 `ios/Podfile`、`ios/Podfile.lock` 和 Xcode Pods 构建阶段。开发机通过 `flutter config --no-enable-swift-package-manager` 固定该方式；`flutter clean` 后重新构建通过。Swift Package Manager 迁移作为独立升级任务，不能在双 SDK 验证期间混入。

## 后果

- 新增 Flutter 插件后需要运行 `pod install` 并提交 Podfile.lock 变化。
- 在官方与 CPF 工具链之间切换后，Flutter 可能重建 `.flutter-plugins-dependencies` 并触发旧的 Manifest 校验；先执行 `cd ios && pod install`，再用 `flutter build ios --simulator --no-codesign --no-pub` 构建。
- 后续升级 Flutter 时重新验证 SPM 插件产品命名，再决定是否迁移。
- 这不是业务代码依赖，不改变 iOS Bundle ID 或原生安全边界。
