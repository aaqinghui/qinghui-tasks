# HarmonyOS M19 最终验收补充证据

日期：2026-11-18

设备：HarmonyOS API 26 模拟器，`127.0.0.1:15556`，逻辑视口 390×844。

## 覆盖项

- 日历列表：选中日起 7 天日期条、按起始日分组、只读外部日程窗口与 Android 对齐。
- 矩阵：四象限和分类筛选保持正常；页内搜索打开后只作用于当前矩阵范围。
- 设置：同步与备份以设置内浮层打开，设置页背景和滚动位置保留。
- 构建：Hypium 177/177、行为向量 25/25、Gallery 检查通过；签名 HAP 已安装启动。
- Release 构建：未签名 HAP 用模拟器调试证书签名后安装启动通过，确认 release
  构建本身可运行；该包不是 AGC 发布签名。
- 真机安装：华为调试证书和真机调试 Profile 签名的 HAP 已安装到 CHZ-AL00
  （UDID 匹配），`EntryAbility` 启动并通过截图确认。

## 截图

- 日历列表：`m19-calendar-list-{light,dark,font200}.png` 与 `-390.png`
- 矩阵：`m19-matrix-light.png` / `-390.png`
- 矩阵搜索：`m19-matrix-search-{light,dark,font200}.png` 与 `-390.png`
- 设置内同步浮层：`m19-sync-overlay-{light,dark,font200}.png` 与 `-390.png`
- Release 启动：`release-hap-launch.png` / `-390.png`
- 真机启动：`real-device-launch.png` / `-390.png`

## 未验证

- 真机安装、通知与代理提醒未在本轮复验；用户真机当前未连接。
- Form Kit 30 分钟平台定时刷新和双账号 B 卡片仍未取得稳定设备证据。
- 最大字号使用 HarmonyOS API 26 系统上限，实际字形缩放约 1.45 倍，不能与
  Android 的 2.0 倍做逐像素等同比对。
