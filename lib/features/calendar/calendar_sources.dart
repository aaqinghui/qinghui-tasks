// Per-device consent and independent file calendars share the existing
// calendar management page. The UI never creates a task implicitly or
// sends native account identifiers to a server.
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:go_router/go_router.dart';
import 'calendar_sharing.dart';
import '../../application/navigation_controller.dart';
import '../../application/transfer_controller.dart';
import '../../data/transfer/transfer_store.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';
import '../../domain/transfer/ics_codec.dart';
import '../../platform/device_calendar_gateway.dart';

class CalendarSources extends ConsumerStatefulWidget {
  const CalendarSources({super.key});
  @override
  ConsumerState<CalendarSources> createState() => _SourcesState();
}

class _SourcesState extends ConsumerState<CalendarSources> {
  String? issue;
  bool busy = false;

  Future<void> choose() async {
    if (busy) return;
    setState(() {
      busy = true;
      issue = null;
    });
    final store = ref.read(transferStoreProvider);
    final lease = store.tasks.ledger.lease;
    try {
      if (!await DeviceCalendarGateway.request()) {
        if (mounted) setState(() => issue = '未获得日历权限。可在系统设置中开启，或选择日历文件。');
        return;
      }
      final rows = await DeviceCalendarGateway.calendars();
      if (!mounted || lease != store.tasks.ledger.lease) return;
      final existing = store.deviceChoices;
      final selected = existing.keys.toSet();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('选择本地日历'),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width,
              child: rows.isEmpty
                  ? const Text('没有可读取的系统日历')
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final row in rows)
                          CheckboxListTile(
                            value: selected.contains(row.id),
                            title: Text(row.name),
                            subtitle: row.account.isEmpty
                                ? null
                                : Text(row.account),
                            onChanged: (v) => update(() {
                              if (v == true) {
                                selected.add(row.id);
                              } else {
                                selected.remove(row.id);
                              }
                            }),
                          ),
                      ],
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || ok != true || lease != store.tasks.ledger.lease) return;
      store.setDevices({
        for (final r in rows)
          if (selected.contains(r.id))
            r.id: (
              name: r.name,
              color: existing[r.id]?.color ?? '#5574D6',
              visibility: existing[r.id]?.visibility ?? 'calendar',
            ),
      });
      ref.invalidate(deviceChoicesProvider);
      if (selected.isNotEmpty) {
        ref.read(deviceRevokedProvider.notifier).setRevoked(false);
        showQhMessage(
          ScaffoldMessenger.of(context),
          '已关联 ${selected.length} 个本地日历',
          actionLabel: '查看日历',
          onAction: () {
            if (!mounted) return;
            final first = rows
                .where((e) => selected.contains(e.id))
                .firstOrNull;
            if (first != null) {
              view(
                first.id,
                first.name,
                existing[first.id]?.color ?? '#5574D6',
                null,
              );
            }
          },
        );
      }
    } on MissingPluginException {
      if (mounted) setState(() => issue = '当前平台可通过日历文件导入日程');
    } on PlatformException catch (e) {
      if (mounted) {
        setState(
          () => issue = e.code == 'unsupported'
              ? '当前系统版本不支持读取本机日程'
              : '无法读取系统日历，请检查日历权限',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(
    String id,
    String title,
    String hex,
    String mode, {
    CalendarFile? file,
  }) async {
    final store = ref.read(transferStoreProvider);
    final ticket = store.tasks.ledger.lease;
    var name = title;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(file == null ? title : '文件日历'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (file != null) ...[
                TextFormField(
                  initialValue: title,
                  decoration: const InputDecoration(labelText: '日历名称'),
                  maxLength: 120,
                  onChanged: (v) => update(() => name = v.trim()),
                ),
                SelectableText('核对码 ${file.code}'),
                SelectableText(file.id),
              ],
              DropdownButtonFormField<String>(
                initialValue: mode,
                decoration: const InputDecoration(labelText: '显示位置'),
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'calendar', child: Text('仅日历')),
                  DropdownMenuItem(value: 'tasks', child: Text('日历、今天和未来 7 天')),
                  DropdownMenuItem(value: 'hidden', child: Text('隐藏')),
                ],
                onChanged: (v) => update(() => mode = v ?? mode),
              ),
              const SizedBox(height: QhSpacing.md),
              Wrap(
                children: [
                  for (final c in const {
                    '蓝色': '#5574D6',
                    '绿色': '#168570',
                    '橙色': '#C47111',
                    '紫色': '#7B6DD8',
                    '红色': '#C74351',
                  }.entries)
                    IconButton(
                      tooltip: c.key,
                      onPressed: () => update(() => hex = c.value),
                      icon: Icon(
                        hex == c.value
                            ? Symbols.check_circle_rounded
                            : Symbols.circle_rounded,
                        color: colorFromHex(
                          c.value,
                          fallback: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 'delete'),
                child: Text(file != null ? '移除文件日历' : '解除关联'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: name.isEmpty
                  ? null
                  : () => Navigator.pop(context, 'save'),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    final remove = choice == 'delete';
    if (remove) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(file == null ? '解除关联？' : '移除文件日历？'),
          content: Text(
            file == null ? '不会删除系统日程。' : '将移除此日历及其日程，已复制的清辉任务保留。可先在导出日历中保存副本。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('确认移除'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    if (ticket != store.tasks.ledger.lease) return;
    if (file == null) {
      final map = store.deviceChoices;
      if (remove) {
        map.remove(id);
      } else {
        map[id] = (name: name, visibility: mode, color: hex);
      }
      store.setDevices(map);
      ref.invalidate(deviceChoicesProvider);
    } else {
      store.changeFile(
        file,
        name: name,
        visibility: mode,
        color: hex,
        remove: remove,
      );
      ref.invalidate(fileCalendarsProvider);
    }
  }

  Future<void> view(
    String id,
    String name,
    String color,
    CalendarFile? file,
  ) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 90);
    final lease = ref.read(transferStoreProvider).tasks.ledger.lease;
    try {
      final upcoming = file == null
          ? await DeviceCalendarGateway.events(
              {id: (name: name, color: color)},
              start,
              end,
            )
          : IcsCodec.parse(file.content).events(start, end);
      if (!mounted ||
          lease != ref.read(transferStoreProvider).tasks.ledger.lease) {
        return;
      }
      final dates =
          upcoming
              .map((e) => e.startDate.isBefore(start) ? start : e.startDate)
              .toList()
            ..sort();
      DateTime? day = dates.firstOrNull;
      if (day == null) {
        final choose = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(name),
            content: const Text('从今天起 90 天内没有日程，可选择其他日期查看。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('查看今天'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('选择日期'),
              ),
            ],
          ),
        );
        if (!mounted || choose == null) return;
        day = choose
            ? await showDatePicker(
                context: context,
                initialDate: start,
                firstDate: DateTime(1900),
                lastDate: DateTime(2199),
              )
            : start;
      }
      if (day == null ||
          !mounted ||
          lease != ref.read(transferStoreProvider).tasks.ledger.lease) {
        return;
      }
      ref.read(calendarFocusProvider.notifier).focus(day);
      ref.read(mainTabProvider.notifier).select(MainTab.calendar);
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on Exception {
      if (mounted) {
        showQhMessage(ScaffoldMessenger.of(context), '无法读取日程，请检查系统日历权限或缩小日期范围');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = ref.watch(deviceChoicesProvider);
    final files = ref.watch(fileCalendarsProvider);
    Widget item(
      String id,
      String title,
      String hex,
      String mode, {
      CalendarFile? file,
    }) => ListTile(
      leading: Icon(
        Symbols.event_rounded,
        color: colorFromHex(
          hex,
          fallback: Theme.of(context).colorScheme.primary,
        ),
      ),
      title: Text(title),
      subtitle: Text(switch (mode) {
        'hidden' => '已隐藏',
        'tasks' => '日历、今天和未来 7 天',
        _ => '仅日历',
      }),
      trailing: mode == 'hidden'
          ? const Icon(Symbols.chevron_right_rounded)
          : IconButton(
              tooltip: '查看日历',
              icon: const Icon(Symbols.calendar_month_rounded),
              onPressed: () => view(id, title, hex, file),
            ),
      onTap: () => edit(id, title, hex, mode, file: file),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (files.isNotEmpty) ...[
          const QhSettingsSectionTitle('文件日历'),
          QhSectionCard(
            margin: EdgeInsets.zero,
            children: [
              for (final f in files)
                item(f.id, f.name, f.color, f.visibility, file: f),
            ],
          ),
        ],
        const CalendarSharing(),
        const QhSettingsSectionTitle('设备日历'),
        QhSectionCard(
          margin: EdgeInsets.zero,
          children: [
            for (final d in devices.entries)
              item(d.key, d.value.name, d.value.color, d.value.visibility),
            ListTile(
              leading: const Icon(Symbols.calendar_month_rounded),
              title: const Text('本地日历'),
              subtitle: issue == null ? null : Text(issue!),
              trailing: const Icon(Symbols.chevron_right_rounded),
              onTap: busy ? null : choose,
            ),
            if (issue != null)
              ListTile(
                title: const Text('导入日历文件'),
                onTap: () => context.push('/transfer'),
              ),
          ],
        ),
        const QhSettingsSectionTitle('在线订阅'),
      ],
    );
  }
}
