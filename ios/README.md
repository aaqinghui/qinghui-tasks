# 清辉清单 iOS 客户端

原生 SwiftUI 客户端，和 Android 共用 `qinghui.tasks.backup` JSON 格式、任务字段、SQLite 本地存储以及思源/S3 同步协议。
备份往返会保留任务的 `pinned` 置顶字段和 `taskFilters` 命名筛选器原始 JSON，避免 Android/iOS 交叉导入时丢数据。
外部日历订阅当前由 Go 服务器与 Android 客户端实现；iOS 可复用同一 `/v1/external-events` 只读接口，但本阶段不做 UI 验收。

## 工程

- 用 Xcode 打开 `QinghuiTasks.xcodeproj`，最低部署版本 iOS 17。
- Swift Package `QinghuiTasks/Package.swift` 包含 SQLite 核心、JSON 备份、思源 API、S3 SigV4 同步和 SwiftUI 界面。
- 开发环境可运行 `cd ios/QinghuiTasks && swift build --target QinghuiTasksApp` 检查 SwiftUI 源码，`swift run QinghuiCoreCheck` 验证 SQLite 与 Android 备份格式往返。
- 核心检查器可通过 `QINGHUI_S3_ENDPOINT`、`QINGHUI_S3_ACCESS_KEY`、`QINGHUI_S3_SECRET`、`QINGHUI_S3_BUCKET` 环境变量连本地 mock；也可用 `QINGHUI_SIYUAN_URL` 与 `QINGHUI_SIYUAN_TOKEN` 验证思源 API。
