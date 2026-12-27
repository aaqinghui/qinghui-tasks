# 习惯打卡 V1 开发记录

## T0 交互验证

独立合成原型 tool/habit_preview.dart 共用正式列表行和进度控件。flutter test --no-pub test/habit_preview_test.dart 在 390 × 844 的 Widget 测试中覆盖 0、3、4、10、30 项，5 例通过。五入口可达，详情删除后可由固定管理入口恢复，今天折叠不影响任务，连续打卡前后第一行坐标相同。四项示例的日周进度分别变化。选择固定管理入口、独立计数、就地更新和今天最多三行。原型仅验证交互，正式持久化、冷启动和设备表现留待后续阶段。

## 范围与证据

主人原话及验收范围见 [PRD](HABIT_TRACKING_PRD.md) 第 1 和 6 节。按原 GPT-6.3 Astra 复核通过的 [技术方案](HABIT_TRACKING_IMPLEMENTATION.md) T0–T5 开发。原文档提交 1851e81a，独立工作树 feat(habits)/habit-tracking-v1 基于 ca87f833。只改这一功能，不在主检出开发，不合并或发布。原评审建议 R2 补验 A 留整份本地排序、B 留接收前排序、空库按共同前像还原或待核对，重新打开均不混排，裁决后收敛。

- 基线复现。test/habit_flow_test.dart 用 QinghuiApp 打开「清单导航」，找不到「习惯」。test/habit_migration_test.dart 在原文件库 v16 上重开，任务保留，缺少六张习惯业务表。两项实际行为断言失败。后续保留同例验证。
- 计划。T0 先用合成数据验证五入口与不同规模。T1 迁移、规则投影、操作和回执。T2 页面、日历、今天、统计和回顾。T3–T4 HTTP、备份、S3、WebDAV 与切换。T5 原生提醒及完整检查。具体字段归属、验收例和测试要求见技术方案。
