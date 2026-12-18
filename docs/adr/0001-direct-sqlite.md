# ADR 0001：直接使用 SQLite，不引入 Drift 代码生成

- 状态：已接受
- 日期：2026-12-19

## 背景

M1 需要在 Flutter 3.50 上开发，同时保留 CPF Flutter 3.44 的构建可能。数据库需要真实事务、外键、迁移和同一套 SQL。

- Drift 2.31 依赖 `sqlite3` 2.x，但 `drift_dev` 2.31 要求 analyzer 8–10，当前 Flutter 3.50 的测试工具链解析到 analyzer 14，依赖求解失败。
- Drift 2.36 切到 `sqlite3` 3.x/native assets，而当前 CPF 发行物仍按 `sqlite3_flutter_libs` 2.x 路线适配。
- 清辉的本地访问集中在任务、子实体和 outbox，查询边界明确，不需要为解决分析器冲突而维护第二套数据层。

## 决策

直接使用 `sqlite3` 2.9.4 与 `sqlite3_flutter_libs` 0.5.42。`QhDatabase` 管理连接、PRAGMA、schema 版本和事务，`TaskRepository` 负责 SQL 与领域映射。工厂允许测试注入内存库和临时文件。

不生成 ORM 模型。所有写入在事务内同时更新实体、子实体和待同步记录；SQL 只使用三端 SQLite 支持的语法。新 schema 只递增 `user_version` 并保留旧迁移分支。

## 后果

- 避免 analyzer 与 ORM 生成器绑定，并继续走可打包真实 SQLite 的路线。
- 需要手写参数化 SQL、映射和 schema 测试；用真实驱动测试覆盖外键、迁移、重开与回滚。
- 后续若引入代码生成，不能改变已落库 schema 和领域模型；必须保留迁移测试。
