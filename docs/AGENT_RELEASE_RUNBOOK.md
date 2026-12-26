# AI 开发、应用、CLI 与服务端发布 Runbook

本文给继续维护清辉清单的 AI 或开发者使用。它回答四类问题：

1. 应用怎样从 release 分支和 tag 正式发版？
2. 后端功能改完后，CLI 和 Skill 是否必须一起改？
3. 服务端怎样从当前 `main` 安全升级？
4. CLI 和 Skill 怎样打包成 GitHub Release，供另一个 AI 直接安装？

安装说明属于 README 和 Release；Skill 只负责安装后的任务操作。不要重新把安装或编译
步骤写回 `.agents/skills/qinghui-tasks/SKILL.md`。

> 发布冻结：没有用户当轮明确的“推送/打 tag/发布”指令，不 push、不打 tag、不创建 Release；
> 只准备候选包并把发布记录写成“未发布/候选”。用户验收后再执行本文的 tag 流程。

## 1. 先判断改动范围

| 改动 | 服务端 | CLI | Skill | 发布顺序 |
| --- | --- | --- | --- | --- |
| 只改服务端内部逻辑，API 和错误码不变 | 更新并部署 | 通常不改 | 通常不改 | 服务端 |
| 新增向后兼容字段或接口 | 更新、补测试、更新 API 文档 | 需要展示或使用该字段时才改 | 命令或行为可见时才改 | 服务端先上线，CLI 后发布 |
| 新增 CLI 命令或参数 | 先提供对应接口 | 必改并补测试 | 补命令说明 | 服务端先上线，CLI 后发布 |
| 重命名、删除接口或改变错误语义 | 视为破坏性变更 | 必须同步改 | 必须同步改 | 升主版本并协调发布 |
| 只改 Skill 文案、安全规则或示例 | 不改 | 通常不改 | 更新并重新打包 | CLI/Skill Release |
| 数据迁移 | 补迁移与升级测试 | 只有协议变化才改 | 通常不改 | 先验证迁移，再部署 |

判断原则：

- 后端接口变了不等于 CLI 必须跟着发版。只有 CLI 需要读写新字段、改变命令行为、
  改变错误解释或新增能力时，才改 CLI。
- 新 CLI 依赖新接口时，**先部署服务端，再发布 CLI**。旧 CLI 必须能在新服务端上继续工作。
- 不为了“版本看起来一致”而修改 CLI；CLI 版本按自身行为兼容性递增。
- 任何影响现有 Android、HarmonyOS 或 iOS 同步协议的改动，都要按仓库根目录
  `AGENTS.md` 的回归门禁处理。

## 2. 联合检查与服务端升级

运行 `./scripts/check-all.sh`，按 [服务端文档](../server/README.md) 构建镜像。在隔离环境验证升级前数据、登录、任务往返、设备授权与旧客户端兼容性。先备份数据库和密钥，再按单独批准的部署计划切换。回滚时保留原镜像与对应配置，不把生产数据复制到仓库。

## 3. CLI 与 Skill 的 GitHub Release

### 3.1 版本规则

- 修复 CLI bug、文档或安装流程：修订版本，例如 `0.3.0 -> 0.3.1`
- 新增用户可见命令、参数或能力：次版本，例如 `0.3.1 -> 0.4.0`
- 不兼容地删除命令、改变参数或协议：主版本
- Git tag 使用 `qinghui-cli-vX.Y.Z`
- Skill 包版本与同一次 CLI 发布一致，例如 `qinghui-tasks-skill-X.Y.Z.tar.gz`

先把代码、README 和 Skill 全部提交到 `main`，再打 tag；不要把 tag 打在文档或 Skill
还没更新的提交上。

`tools/qinghui-cli/cmd/qinghui/main.go` 的 `version` 默认值是开发构建的标识；发布构建
必须通过 `-ldflags="-X main.version=${VERSION}"` 注入正式版本。进入下一轮开发时可以
把默认值推进到下一版 `-dev`，但不要依赖它生成 Release。

### 3.2 发布与验证

[发布工作流](../.github/workflows/release-cli.yml) 为 Linux 和 macOS 的 amd64、arm64 打包 CLI，并另打 Skill 包。只有推送匹配标签时才创建 Release，手动运行不发布。标签必须有对应的 `docs/releases/<tag>.md`，不替换已发布资产。按 [CLI 安装说明](../tools/qinghui-cli/README.md) 下载并核验两份压缩包的 SHA-256、版本、许可和 Skill 文件，再用合成账号验证设备授权与任务读写。
