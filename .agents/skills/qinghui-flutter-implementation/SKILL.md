---
name: qinghui-flutter-implementation
description: 清辉清单 Flutter 功能开发、缺陷修复和架构实现的工作流。涉及生产代码或验证入口时使用。
---

# 实施流程

1. 读 [AGENTS.md](../../../AGENTS.md)、[架构](../../../docs/ARCHITECTURE.md)和当前阶段。
2. 从功能入口追到 Android 参照、状态写入者、失败/取消/返回和最近测试。只扩读到足以动手。
3. 对行为变化先固定输入与预期；高风险数据或同步变化先让回归在生产入口失败。
4. 业务规则进入领域/应用层，页面不直接写 SQLite，原生层不复制任务规则。优先复用已有组件、Repository 和命令。
5. 同步更新测试、生成物和状态文档。运行 `./scripts/check.sh`；数据变化另跑真实 SQLite 测试。
6. 按影响提交英文 Conventional Commit。设备与构建未执行时明确写未执行。

不要把旧 Kotlin/ArkTS 文件逐行翻译成 Dart。复用产品行为、数据契约、设计 JSON 和测试向量，实现符合当前 Flutter 架构。
