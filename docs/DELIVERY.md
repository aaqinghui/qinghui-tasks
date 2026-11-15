# 清辉清单交付说明

## 1. 本次交付

- 推荐安装包（R8 优化，0.9.0 / versionCode 14）：`app/build/outputs/apk/release/app-release.apk`
- Release 大小：`2,111,424` 字节（约 2.0 MiB）
- Release SHA-256：`e2b533b2cfeb7cc8219fcaaec0dc58a48859a59dc4a05147f8d6114dadf3faca`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`3bee88b28f378f0122f40a62bd2eb827386dd1c5a6a75b97baedf26a5db56fcf`
- 主工程说明：`README.md`
- Agent 开发规范：`AGENTS.md`
- 性能红线与压测手册：`docs/PERFORMANCE.md`
- 服务器：`server/`，FastAPI + MySQL/SQLite
- Agent CLI：`tools/qinghui-cli/`
- Codex Skill：`.agents/skills/qinghui-tasks/`
- 数据模型与 API：`docs/DATA_MODEL.md`、`docs/API.md`

## 2. 首次使用

1. 安装 APK：`adb install -r app/build/outputs/apk/release/app-release.apk`
2. 打开侧栏 →「设置」→「同步与备份」→「清辉服务器」。
3. 填入服务器地址和 `QINGHUI_API_TOKEN`，点击「测试连接」后保存。
4. 允许通知和精确闹钟，按需添加「清辉今日」桌面小组件。
5. CLI 配置：

```bash
export QINGHUI_API_URL="https://tasks.example.com"
export QINGHUI_API_TOKEN="qh_pat_..."
export QINGHUI_TIMEZONE="Asia/Shanghai"
```

自然语言新增：

```bash
qinghui add "明天下午三点交周报 #工作 !高 提前30分钟" \
  --idempotency-key codex-20261113-001
```

服务器部署：

```bash
cd server
cp .env.example .env
# 修改密码和 token
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

## 3. 验证结果

| 验收项 | 结果 |
| --- | --- |
| Android Debug / R8 Release 构建 | 通过 |
| Kotlin JVM 测试 | 57 个通过（新增重复实例跨查询区间投影、upsert 保留无关任务、筛选器备份等回归） |
| Compose UI 设备测试 | 10 个通过（含未保存编辑提示、编辑返回层级、任务快捷操作） |
| Android lint | 0 error，76 warning，3 hint |
| 服务器测试 | 15 个通过（含父任务存在性/环检测、缺失 version、迁移表） |
| iOS 核心检查 | `swift build` 与 `QinghuiCoreCheck` 通过（备份筛选器、pinned、重复实例改期往返） |
| Release 设备安装 | `emulator-5556` 安装成功，实际版本 `0.9.0 (14)` |
| 数据安全 | 全量保存改为 upsert；仅同步过的任务删除时保留 tombstone；HTTP-only 任务同样覆盖 |
| 重复任务 | 单次改期后可在新日期投影；完成/跳过只影响当前实例；小组件完成实例而非整个系列 |
| 任务编辑 | 有未保存修改时关闭会二次确认；重复系列删除文案改为“删除重复系列” |
| 筛选器管理 | 管理页可直接编辑并递增版本；删除保留二次确认；不可达的旧管理弹窗已移除 |
| 状态与日期语义 | 今天、逾期、未来 7 天统一按跨日覆盖与重复实例展开；抽屉与筛选器使用相同语义 |
| 快速录入 IME | 标题、描述、多行描述切换时面板底边与键盘间隙均为 `0px` |
| Release 性能门禁 | **未通过**，详见下方 |
| 矩阵 | 左对齐白卡、整卡打开详情、无任何完成控件或完成回调 |
| MySQL DDL | SQLAlchemy MySQL dialect 编译通过 |
| Docker Compose | 配置解析通过 |

### 3.1 500 条任务 Release 性能

设备为 `emulator-5556`（`qinghui_visual_api36`）。0.9.0 最终包结果：

| 指标 | 结果 |
| --- | --- |
| 15 次 Tab 切换，点击到辅助内容 | 中位 `283.65ms`，最大 `355.64ms` |
| Tab 窗口帧 P50 / P95 / 最大 | `33.59 / 61.17 / 67.02ms` |
| 月历展开帧 P50 / P95 / 最大 | `17.97 / 43.94 / 47.51ms` |

门禁要求点击最大 `<300ms`、Tab/展开 P95 `<=25ms`，本轮未通过。使用同一模拟器
复测旧基线 `b05ad14 (0.8.1)` 也未通过：点击中位/最大 `258.32 / 331.37ms`，
Tab P95 `61.69ms`，展开 P95 `44.84ms`。因此当前 `emulator-5556` / SwiftShader
环境不能作为通过证据，也不能把本次失败归因于本轮改动；需要实体机或稳定硬件加速
环境重新建立门禁基线后再优化。

## 4. 仍需部署环境确认

- 本机没有连接真实公网服务器；HTTPS 反向代理、域名和防火墙需要在用户服务器上配置。
- MySQL DDL 和 Compose 配置已验证，但本次运行验证使用 SQLite；生产首次启动应检查 MySQL 日志与备份策略。
- 微信/Harmony Agent 本体未在本机接入；已提供通用 HTTP API、CLI、Skill 和幂等策略。
- 通知需要系统授权精确闹钟；部分厂商系统还需要允许自启动/后台运行。
- 小组件已通过真实 AppWidgetHost 验证，不同桌面启动器的尺寸和预览样式可能略有差异。
- Release 已启用 R8 和资源收缩，但目前仍使用本地 debug 签名；长期分发前应配置正式签名。
- iOS/鸿蒙客户端未在本机完成模拟器验收，不作为本次 Android 交付的阻塞项。
- `MainActivity.kt` 中仍保留已不可达的旧 `TaskEditorDialog`，且主文件仍偏大；
  这是后续拆分架构债，不影响当前功能与构建。

## 5. 数据与安全

- 服务器是主同步链路时，思源/S3 不会自动同时覆盖主数据。
- API Token 在 Android 使用 Keystore 加密，在 CLI 从环境变量读取。
- 服务端当前从 `QINGHUI_API_TOKEN` 环境变量验证个人 token；不要把 `server/.env` 提交到 Git。
- 生产环境必须使用 HTTPS，数据库只在内网暴露，并定期备份 MySQL volume。
- 任务写入使用版本号和 mutation 幂等；冲突保留远端快照，交给用户选择。
