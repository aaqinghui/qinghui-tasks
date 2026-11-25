# HarmonyOS 代理提醒权限申请

## 现象

模拟器调用 `reminderAgentManager.publishReminder()` 返回 `1700002`，
`getValidReminders()` 为 0。官方错误说明包括“当前应用可用提醒数量为 0”，
属于代理提醒管控，不是客户端参数或时区错误；模拟器没有可用的提醒配额。

## 申请入口

使用已实名认证的华为开发者账号，在 AppGallery Connect 提交：

1. 进入“开放能力管理”。
2. 找到“代理提醒”。
3. 选择应用 `com.qinghui.tasks`，提交使用场景和截图。
4. 审核周期以 AGC 页面为准（常见约 8 个工作日）。

如页面没有入口，可按华为当前文档要求发送邮件到 `hwpush@huawei.com`，
邮件主题写明“代理提醒权限申请 + 清辉清单 + com.qinghui.tasks”。

## 申请文案

> 应用名称：清辉清单
>
> 应用包名：com.qinghui.tasks
>
> 开发者：清辉清单维护者
>
> 应用分类：效率 / 任务与日程
>
> 申请权限：代理提醒（PUBLISH_AGENT_REMINDER）
>
> 使用场景：用户在任务上主动设置日期和时间后，应用需要在应用进程退出或设备
> 重启后仍按时提醒任务到期；重复任务按下一次发生时间提醒。通知提供“完成”和
> “稍后提醒”动作，点击通知回到对应任务。提醒只由用户逐任务设置，不用于广告、
> 营销或批量推送。
>
> 必要性：任务管理应用的核心路径是“设置时间 → 到点提醒 → 完成或稍后”。
> Calendar Kit 只能写入系统日历，不能提供任务深链、完成动作和稍后提醒，
> 因此需要代理提醒能力。
>
> 频率：由用户逐任务决定，通常每天数次；修改或删除任务时会取消对应提醒。

## 附件建议

- 任务编辑器日期/时间截图：`docs/harmony/evidence/page-parity/settings-editor-quick-add/harmony-editor-light-390.png`
- 任务列表和日历截图：`docs/harmony/evidence/final-acceptance/m19-calendar-list-light-390.png`
- 应用分类/包名截图：在 AGC 应用信息页截取。

## 通过后的复验

```bash
cd harmony
export QH_HDC_TARGET=<真机 hdc 目标>
python3 scripts/verify-reminders.py
```

必须确认：

- 到点触发通知；
- 点击“完成”后任务完成并取消后续提醒；
- 点击“稍后提醒”后按新时间再次触发；
- 修改日期、删除任务和重复任务下一次实例会取消/重建提醒。
