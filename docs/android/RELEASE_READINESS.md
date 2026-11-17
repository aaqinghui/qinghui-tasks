# Android 发布就绪审计

审计日期：2026-11-17
分支：`android`
审计基线 HEAD：`035ec91 Merge branch 'main' into android`
审计提交：`85184ab`、`3b8a341`

## 1. 功能摘要

本分支冻结在 `1.2.0 (20)`，覆盖 Android 主线交付能力：

- 任务、矩阵、日历三个主分区，抽屉、底栏顺序、返回栈和安全区。
- 今天/收集箱/清单/搜索/已完成归档和任务编辑器。
- 重复任务、检查项、提醒、通知动作和本地 JSON 备份。
- 清辉服务器登录/同步/冲突，思源和 S3 兼容同步。
- 外部 ICS/WebCal/CalDAV 只读日历。
- Qh 组件基线、46 个统一 SVG、debug Gallery、fixture 页面金标和 390×844
  参考证据。

本波不新增功能，只做发布就绪审计。

## 2. 分支与合并审计

- `git status --short --branch`：`## android`，工作树 clean。
- 审计基线时 `main..android` 为 48 个提交（39 个非合并提交）；审计元数据提交
  单独计数，分支总数最终以 `git rev-list --count main..android` 为准。
- 文件变化：`app/` 61、`docs/android/` 108、`tools/` 5，共 174 个文件。
- 审计基线共享文件变化：**无**。第十四波按技术负责人授权新增
  `design/parity/behavior-vectors.json` 和 `docs/parity/BEHAVIOR_VECTORS.md`；
  未修改 `design/tokens.json`、现有 token/图标或其他共享文档。
- `app/build.gradle.kts` 只移除了 `material-icons-extended` 依赖，版本号和签名
  配置未改。
- `git merge-tree --write-tree android harmony` 退出码 0；
  `main..android` 与 `main..harmony` 没有同名文件交集，预计无文件级冲突。
- 合并后仍需重跑双端并排金标，确认共享契约没有语义漂移。

## 3. 验证矩阵

| 检查 | 结果 |
| --- | --- |
| `./gradlew :app:testDebugUnitTest` | 76/76 通过 |
| `./gradlew :app:assembleDebug` | 通过 |
| `./gradlew :app:lintDebug` | 0 error，85 warning |
| `./gradlew :app:assembleDebugAndroidTest` | 通过 |
| `./gradlew :app:assembleRelease` | 通过 |
| `./gradlew :device-tests:assembleDebug` | 通过 |
| `InteractionRegressionTest` | 44/44，84.156 秒 |
| `BehaviorVectorsTest` | 7 个测试方法 / 25 个共享向量全部通过 |
| `DevicePerformanceTest#quickAddStaysAttachedWhenFocusMovesBetweenFields` | 1/1；运行前 `pm clear`，连续 3 次通过 |
| `tools/qh_usage_audit.sh --strict` | 退出码 0，全部欠账为 0 |
| `tools/qh_page_goldens.sh` | 退出码 0，390×844 页面金标已重生成 |
| `tools/qh_parity_goldens.sh` | 退出码 0，QhGlyph 语义映射 5 项 |
| `emulator-5556` 走查 | 今天 → 矩阵 → 日历 → 设置 → 返回恢复日历，正常 |

未运行 500 条 Release 性能门禁；该门禁仍按用户要求挂起。

## 4. 发布产物

| 项目 | 值 |
| --- | --- |
| versionName | `1.2.0` |
| versionCode | `20` |
| APK | `app-release.apk` |
| 大小 | `2,144,452` bytes |
| SHA-256 | `b805a7ae8cc63419bda060056641958e543234380ad626745931177cf51547f5` |
| 签名 | Android Debug 证书，`CN=Android Debug` |
| 证书 SHA-256 | `0037e95b83935cd4e70093f1099ecb8a68e9f2935db0d21f901cf95ff0e6767d` |
| 冷启动 | `COLD`，约 516ms（`emulator-5556`，fixture 数据） |

release Manifest 不包含 `QhGalleryActivity`/`QhGoldenSeedActivity`，APK 内也不
包含 `qh_gallery`、`qh_parity` 或 fixture asset。

## 5. 提交列表

以下为审计基线 `035ec91` 的完整业务提交列表；`85184ab`、`3b8a341` 及本文件的
修正提交是发布审计元数据，不计入功能提交。

```text
035ec91 Merge branch 'main' into android
6e99c15 测试：确认主页面拆分无行为回归
45b4519 重构：抽取任务、矩阵与日历页面内容
1f17783 文档：记录第十一波设备回归结果
a0b8391 文档：更新 Harmony 对照参考索引
d88922f 测试：补充 Android 剩余功能参考金标
17e6491 测试：补充同步设置与管理弹窗回归
30dd5d4 重构：抽取项目分类标签管理弹窗
7cc815e 重构：抽取同步设置与冲突弹窗
fd4e69d Merge branch 'main' into android
439fe41 测试：补充 R8 与日历页面回归
ca7b3c5 重构：抽取选中日期任务列表
e75a17d 重构：抽取日历页头与溢出菜单
cb87513 Merge branch 'main' into android
91e05d0 测试：更新日历筛选/分页/年视图金标
4fcd0b0 重构：抽取年视图组件
c0bc76f 重构：抽取月份分页容器
8193f8c 重构：抽取日历筛选条
930cda9 Merge branch 'main' into android
39d41c9 文档：校正任务编辑器拆分行数
90b0d67 测试：重生成 fixture 页面金标
1bf7408 重构：拆分任务编辑器顶部栏与高级面板
7cfdf52 测试：接入双端共享页面夹具
aa15178 Merge branch 'main' into android
1fc942c 文档：记录双端页面差异与修正建议
3d14a91 测试：新增 Android 与 Harmony 并排金标
7967034 修复：统一并排审计发现的 Android 基线
427b08b Merge branch 'main' into android
4c99140 测试：更新时间轴与编辑器金标
d25da1c 界面：清理第一批页面语义色
ccd6c7d 重构：抽取任务编辑器页面组件
ebe187a 重构：抽取日历时间轴组件
d553046 Merge branch 'main' into android
5ceab71 测试：更新图标与页面金标
c71ece8 重构：抽取月历日期格组件
3e96216 重构：抽取矩阵象限组件
f209597 界面：补齐三端 SVG 图标源
5d995ba Merge branch 'main' into android
d44a354 文档：记录图标清单与剩余欠账
a65ff4f 界面：迁移高频图标到 QhIcon
21ff4bb 界面：建立三端统一 SVG 图标源
611e329 测试：补充 Android 页面金标与参考文档
e841eab 重构：抽取抽屉、页头与图标入口
f4e27ed 界面：修正 Gallery 尺寸与深色对比度
e0be06c Merge branch 'main' into android
a36e399 文档：补充 Android 组件欠账清单
101520b 界面：新增 Android Qh 组件 Gallery
0bc366b 重构：抽取任务行并收口高频页面组件
```

## 6. 与 Harmony 的合并建议

1. 先把 `harmony` 合入 `main`，构建 Harmony 包并重跑其设备验收。
2. 再把 `android` 合入 `main`；当前 `android` 已包含最新 `main`（`035ec91`），
   预计无冲突。
3. 两端进入同一 `main` 后，用当前 fixture 重跑 `tools/qh_parity_goldens.sh`，
   确认并排图不是旧证据。
4. 合并后重新生成 release APK，因为提交号、签名和构建时间会变化。

## 7. 发布前必须人工确认

- [ ] 配置正式签名 keystore，不再使用 Android Debug 证书。
- [ ] 按发布策略递增 `versionCode`，确认 `versionName` 与商店文案。
- [ ] 在正式签名包上重跑 release 构建、冷启动、任务/矩阵/日历/设置和通知授权。
- [ ] 对真实清辉服务器验证登录、401、冲突、断网重试和外部日历。
- [ ] 在 Android 8/12/16 或至少两台真机检查状态栏、导航栏、IME、200% 字体。
- [ ] 跑完 500 条 Release 性能门禁，记录帧 P95 和点击延迟。
- [ ] 确认正式包不含 debug Activity、fixture asset 和测试数据。
- [ ] 归档 ProGuard/R8 mapping、APK SHA-256 和 release notes。
- [ ] 合并 Harmony 后完成双端同状态金标和手势录屏。

## 8. 已知风险

- 500 条性能门禁挂起，当前 release APK 不能作为性能验收结论。
- release 仍使用 debug 签名，不能作为正式分发包。
- Harmony 分支尚未合入 `main`，双端一致性尚无最终合并后证据。
- `DevicePerformanceTest` 的快速录入用例依赖 IME 窗口状态；运行前必须
  `pm clear com.qinghui.tasks`，否则偶发失败。
- 模拟器冷启动和性能数据波动较大，正式发布前需在目标真机复测。
