# 清辉清单交付说明

## 1. 本次交付

- 推荐安装包（R8 优化，0.7.1）：`app/build/outputs/apk/release/app-release.apk`
- Release SHA-256：`dabc89ced9ddde881cc04582affeea6f4220171435c4e895fc423ba21718722c`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`022f079f09a5eaef82428d9f3be87af3f23e15b95f9997e716081b2125116e81`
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
| Kotlin JVM 测试 | 22 个通过（9 个快速录入、4 个月份分页、4 个设置偏好、5 个日历投影） |
| Compose UI 设备测试 | 5 个通过（矩阵无完成入口、录入贴合键盘、页面保留、展开固定测量、快速翻月） |
| 优化包黑盒设备测试 | 2 个通过（500 任务切换/展开帧数据、标题/描述焦点均为 0px 键盘缝隙） |
| Android lint | 通过，无 error |
| 服务器测试 | 11 个通过 |
| CLI 自然语言写入 | 创建、幂等重试、查询通过 |
| CLI → Android 同步 | `emulator-5556` 回到前台后自动拉取成功 |
| Android → 服务器同步 | 本地任务、完成状态、标签推送成功 |
| 日历视图 | 列表、年、月、周、3日、日六种模式逐项切换通过 |
| 月视图共存 | 简约圆点月历与完整日程月历可在溢出菜单切换并记忆 |
| 日程月历 | 默认占满内容区，日期格直接显示标题、分类色条、完成态和 `+N`；点击后月历内部展开当天任务卡 |
| 展开交互 | 周行、任务卡高度和透明度连续动画；展开态返回只收起任务卡；FAB 自动隐藏并替换为当天添加按钮 |
| 月份手势 | DOWN/MOVE 确认真实跟手；连续快速滑动严格为 11→12→1→2→3 月，每次只跨一个月 |
| 日历筛选 | 分类、清单、标签筛选通过；月份/选中态动画接入 |
| 通知 | 到期投递、高重要性频道、完成动作与后台同步通过 |
| 桌面小组件 | AppWidgetHost 真实渲染任务、快捷新增、勾选完成通过 |
| 主 Tab 交互 | 已访问页面保留组合；未选择页不放置/绘制/点击，15 次快速切换无重建 |
| 页面状态 | 任务/矩阵/日历滚动位置、搜索前后位置、日历筛选在切换后恢复 |
| 返回层级 | 搜索、抽屉、快速录入、任务编辑、设置子页、管理编辑逐层返回通过 |
| 手势边界 | 月份网格、日期条、三日/周/日时间轴横滑；主页面不抢手势 |
| 触控反馈 | 圆形日期、完成按钮、筛选 chip 使用自定义按压/触觉，无方形 ripple |
| 撤销 | 完成任务后 Snackbar 可撤销，恢复任务与提醒状态 |
| 大字体 | 2× 系统字体下任务日期条、月历日期格、日历顶栏不再被裁切 |
| 字体设置 | 紧凑/标准/大号偏好通过字体密度缩放；2× 系统字号下抽屉分类、设置页可换行 |
| 导航入口 | 设置仅保留侧边栏入口；任务、矩阵、日历均可打开侧边栏 |
| 动态底栏 | 页面显示、隐藏、排序与单 Tab 模式通过；单 Tab 根页返回正确，系统导航栏不遮挡内容 |
| 主题 | 浅色、深色、跟随系统、四套品牌色和 Android 12+ 动态取色通过；品牌色选择会关闭动态取色 |
| 已完成策略 | 展开/折叠/隐藏通过；隐藏后归档页仍可见，重复实例完成态在月历中同样过滤 |
| 通知品牌 | 实战闹钟投递、任务名标题、单色通知图标、完成/稍后 10 分钟动作通过 |
| 任务编辑 | 高频字段默认可见；检查清单、链接、标签、优先级、看板、重复等折叠 |
| 性能 | 500 条任务：Tab 点击到辅助内容中位 239ms、最大 278ms；窗口帧 P95 20.2ms |
| 展开性能 | 月历反复展开/收起：帧耗时 P50 17.2ms、P95 18.1ms、最大 21.7ms |
| 矩阵 | 左对齐白卡、整卡打开详情、无任何完成控件或完成回调 |
| 录入键盘 | 标题、描述和多行描述之间切换时，面板底边与 IME 均为 0px |
| MySQL DDL | SQLAlchemy MySQL dialect 编译通过 |
| Docker Compose | 配置解析通过 |

## 4. 仍需部署环境确认

- 本机没有连接真实公网服务器；HTTPS 反向代理、域名和防火墙需要在用户服务器上配置。
- MySQL DDL 和 Compose 配置已验证，但本次运行验证使用 SQLite；生产首次启动应检查 MySQL 日志与备份策略。
- 微信/Harmony Agent 本体未在本机接入；已提供通用 HTTP API、CLI、Skill 和幂等策略。
- 通知需要系统授权精确闹钟；部分厂商系统还需要允许自启动/后台运行。
- 小组件已通过真实 AppWidgetHost 验证，不同桌面启动器的尺寸和预览样式可能略有差异。
- Release 已启用 R8 和资源收缩，但目前仍使用本地 debug 签名；长期分发前应配置正式签名。
- iOS/鸿蒙客户端未在本机完成模拟器验收，不作为本次 Android 交付的阻塞项。

## 5. 数据与安全

- 服务器是主同步链路时，思源/S3 不会自动同时覆盖主数据。
- API Token 在 Android 使用 Keystore 加密，在 CLI 从环境变量读取。
- 服务端当前从 `QINGHUI_API_TOKEN` 环境变量验证个人 token；不要把 `server/.env` 提交到 Git。
- 生产环境必须使用 HTTPS，数据库只在内网暴露，并定期备份 MySQL volume。
- 任务写入使用版本号和 mutation 幂等；冲突保留远端快照，交给用户选择。
