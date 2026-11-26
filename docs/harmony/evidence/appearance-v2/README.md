# 鸿蒙全局外观 v2 证据

## 设计与验收入口

- 共享基线 `4f605c6`、`b0379e0`、`3680079`、`6425a8a`、`5c2150a`。鸿蒙生成器读取共享目录、令牌和验收样例。
- 本机验收目录 `harmony/build/appearance-v2/`。10 条测试任务来自共享合成样例，写入专用测试实例。设备截图和布局转储保存在此目录。
- 独立测试实例 `qinghui_appearance_v2_390`，HarmonyOS 7.0.0.107、API 26、1170 × 2532px @ 480dpi，HDC `127.0.0.1:15560`，以 `-noWindow` 启动。
- 页面、浮层与平台宿主例外见[组件文档](../../COMPONENTS.md#全局外观-v2-生产入口)。

## 构建与本机检查

| 检查 | 结果 | 本机记录 |
| --- | --- | --- |
| Hvigor Debug `assembleHap` | 通过 | `build-final.log` |
| OpenHarmony Debug 验签与 HAP ZIP 完整性 | 通过 | `sign-final.log`、`final-sha256.txt` |
| 完整本地 Hypium | 241 通过、0 失败、0 错误、0 跳过。其中外观套件 23 项。沿用卡片视觉调整前已通过的完整套件 | `hypium-results.txt`、`hypium-final.log` |
| 目录和共享样例 | 38 场景、24 页面、28 角色、13 排布。6 个解析案例、7 个拒绝案例和 1 个 v1 映射 | `check-appearance-catalog.mjs` 与 `check-appearance-cases.mjs` |
| Gallery 静态与资源 | 30 条固定文案、32 个颜色、46 个 SVG、生产页面直接调用 `QhGlyph` 为 0 | `check-gallery.mjs` |
| 脚本和差异检查 | Shell 语法、Python 编译、`git diff --check` 通过 | 本轮命令输出 |

Hypium 覆盖规则字段优先级、两套默认值、单页和整类控件例外、恢复旧设置、UTF-8 上限、损坏与错误排列、保留上一份应用规则、导入省略模式与品牌、时间轴换算、大字／窄屏判定和旧 Form Kit 绑定。

## 设备走查

设备驱动 `harmony/scripts/verify-appearance-device.py` 接受显式的 `QH_HDC_TARGET` 和本机 `HDC_BIN`。在装包且已写入合成样例的独立设备上依次运行 `calm`、`cards`、`compact`，可比对菜单、编辑操作、区块和矩阵坐标。坐标取自 ArkUI 控件树。

| 核对项 | 设备观察 | 本机证据 |
| --- | --- | --- |
| 清爽今天与编辑 | 正文显示实际逾期、今天和已完成分组。编辑截图显示待办、安排、底部保存。保存文字的顶部为 y=2317px | `device/today-calm-390.png`、`device/editor-calm-390.png`、`device/calm.json` |
| 清爽日历菜单 | 一级锚定。二级按返回回到一级，再按返回关闭。关闭后控件树记录 `qh-calendar-menu` 的 `focused=true` | `device/calendar-calm-layout.json`、`device/calm.json` |
| 平面矩阵、看板、年历 | `3ecca79` 的矩阵保持双列与四种底色，任务条保留对应色条。看板任务使用中性表面与留白。年历 1–3 月同排、4 月在下一行，当前月浅底和日程点可见 | `device/matrix-calm-390.png`、`device/matrix-calm-flat-cards-390.png`、`device/board-calm-flat-cards-390.png`、`device/year-calm-flat-cards-390.png`、`device/cards.json` |
| 紧凑、草稿与保留页面 | 草稿对照先变为顶部保存与安排先行。应用后返回已访问的矩阵即变为纵向分组，四组可滚动。真实编辑保存顶边 y=538px，安排在待办前 | `device/appearance-compact-draft-390.png`、`device/editor-compact-390.png`、`device/matrix-compact-390.png`、`device/compact.json` |
| 紧凑年历与菜单 | 年历每行两月。一级呈底部操作表，二级连续返回恢复一级和三点按钮，控件树确认三点获得焦点 | `device/calendar-compact-menu-390.png`、`device/compact.json` |
| 非法规则 | 实际规则文本框提交 v9 后显示版本错误，随后退出草稿 | `device-override.log` |

最终 Debug HAP 为 `harmony/build/appearance-v2/qinghui-appearance-v2-api26-debug.hap`。SHA-256 为 `2cb749d85f7878b121fafba52a05b38ebfbdcfa51564e91b97eff88bd6dbf7a0`，代码提交 `8bd486b`。`install-final.log` 记录该包覆盖安装与成功启动。保留的清爽初始对照来自 `2199394`，修改后卡片对照与紧凑走查来自 `3ecca79`。最终包另把独立任务浮层现有控件接入所属页面的主题作用域。

## 性能采样与剩余验证

清爽包在同一独立实例的一次应用启动日志中，从 `EntryAbility created` 到 `Task shell loaded` 为 249 毫秒（PID 4514，`guest-hilog.log`）。这段采样覆盖 Ability 创建至内容加载回调。帧耗时和 500 条任务负载未测。

首次验收前设备锁屏，`aa start` 返回 `10106102`。原独立实例冷启动、唤醒并上滑后恢复走查，前后两版矩阵截图均来自该实例。补验合法文本时，小艺输入法首次启动说明遮挡了规则页。最终包回装后的屏幕截图为黑屏，控件树返回 `Get window nodes failed`。收到收尾指令后结束设备操作，单页覆盖和强杀重启、安装后的暗色／200% 字体、布局文件往返、最终浮层样式以及桌面 Form Kit 实际发布与刷新均待走查。布局优先级、导出缺省字段和旧卡片绑定已有本地 Hypium 覆盖。

独立实例已停止（`emulator-release.log`）。可见设备保留给需求方。
