---
name: qinghui-lead-implementation
description: 清辉清单源码、行为或开发流程变更的负责人工作流。按影响选证据和收口命令。纯问答、只读审查和只打已有提交的包不加载。
---

# 实施与验收

沿用根 AGENTS.md 的权限、工作树、产品边界与合并规则，已读材料不重复加载。开工简报一行写工作树、分支、共同体验、范围、已核实依据和预定验证。无需复制用户原文或输出长计划。

## 读到哪里可以动手

- 能指出生产入口、状态写入者、失败或取消路径、预期变化和验证手段后停止扩读。修复先找能失败的测试。证据不足才扩到下一层，说明待验证假设。找不到缺陷就报告边界，不靠调参交差。
- 跨端行为先定共同结果，再跟两端实际生产路径。平台实现正确时保留它并验证。公共层先列所有调用方，提交说明标出入口与状态。注释用英文说明约束、兼容和镜像；大文件与同步、迁移、跨端、助手契约文件的头注释及公共接口按开发细则 §4。
- 只改测试先验证它能捕获目标错误。只改文档、开发技能或工具时核对引用、实际命令和对应工具测试。若影响构建或产品行为，追加相应门禁。

## 最终检查按影响叠加

| 变更 | 必做 |
|---|---|
| 客户端代码或行为 | Android `./gradlew :app:testDebugUnitTest :app:assembleDebug`，鸿蒙按 docs/harmony/BUILD.md 配环境后在 harmony 执行下方两条命令。检查 Hypium 结果文件中每个 result，不能只看进程成功。 |
| UI、共享契约、生产接线 | 执行下方共享检查。UI 另跑 `./gradlew :app:lintDebug` 和相关 Compose 回归。改 androidTest 加 `:app:assembleDebugAndroidTest`，未上设备写“instrumentation 已编译，未执行”。 |
| 控制策略或交互生成 | 各生成器按 --help 生成两端并 --check，行为向量更新后运行 node harmony/scripts/export-behavior-vectors.mjs 和 python3 tools/check_behavior_vectors.py。校验生成物不能代替双端行为测试。 |
| 服务端、CLI | 在 server、tools/qinghui-cli 各受影响目录执行 `go test ./... && go vet ./...`。同步协议另在 tools/sync-contract-runner 执行 `go test -count=1 -report "$(mktemp)"`，验证所有消费端与旧数据。 |
| Web 后台、助手运行时 | web/admin 执行 pnpm install --frozen-lockfile、pnpm typecheck、pnpm test、pnpm build:embed。tools/agent-runtime 执行 npm ci、npm test、npm run build，运行时变更 npm run sync 后核对双端资产及宿主。在线测试跳过须明示。 |
| 工具与流程 | 对应脚本测试，Python 工具可用 `python3 -B -m unittest discover -s tools -p 'test_*.py'`。改变 CI 时核对依赖和实际执行命令。 |

鸿蒙单测和构建（不列设备）

```sh
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

共享检查（仓库根目录，discover 已包含交互基础测试）

```sh
python3 -B -m unittest discover -s tools -p 'test_ui_*.py'
python3 tools/generate_page_catalog.py --check
python3 tools/check_qh_visual_ownership.py
python3 tools/check_ui_presentations.py android --root . --design-root .
python3 tools/check_ui_presentations.py harmony --root . --design-root .
```

## 交接

给出基线与 HEAD、证据位置、修复提交、验证命令及计数、失败与待验项。按根规则触发只读审查。功能或修复交付按开发细则 §7 生成可验收候选包，核对版本、签名、路径、SHA-256。设备和发布须分别获当轮明确授权。
