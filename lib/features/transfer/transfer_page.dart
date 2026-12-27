// Local transfer hub. Parsing and encoding never require an HTTP account.
// Only a confirmed preview may issue a write. Async results are tied to the
// dataset and authorization generation that opened the system picker.
import 'dart:isolate';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';
import '../../application/task_controller.dart';
import '../../application/calendar_gateway.dart';
import '../../application/s3_controller.dart';
import '../../application/transfer_controller.dart';
import '../../data/database/qh_database.dart';
import '../../data/transfer/transfer_store.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/system_timezone.dart';
import '../../domain/transfer/csv_table.dart';
import '../../domain/transfer/export_scope.dart';
import '../../domain/transfer/ics_codec.dart';
import '../../domain/transfer/task_csv.dart';
import '../../platform/document_gateway.dart';
import '../tasks/task_editor_sheet.dart';

part 'transfer_preview.dart';
part 'transfer_export.dart';

class TransferPage extends ConsumerStatefulWidget {
  const TransferPage({super.key});
  @override
  ConsumerState<TransferPage> createState() => _TransferState();
}

class _TransferState extends ConsumerState<TransferPage> {
  static const _docs = DocumentGateway();
  String? _busy;
  int _generation = 0;
  bool _writing = false;
  TransferStore get store => ref.read(transferStoreProvider);
  void _say(String message) =>
      showQhMessage(ScaffoldMessenger.of(context), message);

  Future<void> _run(
    String label,
    Future<void> Function(bool Function() valid) action,
  ) async {
    if (_busy != null) return;
    final ticket = ++_generation, lease = store.tasks.ledger.lease;
    bool valid() =>
        mounted && ticket == _generation && store.tasks.ledger.lease == lease;
    setState(() => _busy = label);
    try {
      await action(valid);
      if (mounted && ticket == _generation && !valid()) _say('同步目标已变化，请重新预览');
    } on FormatException catch (e) {
      if (valid()) _say(e.message);
    } on DocumentGatewayException catch (e) {
      if (valid()) _say(e.message);
    } on Object {
      if (valid()) _say('操作未完成，请检查文件格式和可用空间');
    } finally {
      if (mounted && ticket == _generation) {
        setState(() {
          _busy = null;
          _writing = false;
        });
      }
    }
  }

  Future<void> _open(String kind) async {
    if (kind == '滴答清单') {
      final ok = await _confirm(
        context,
        '从滴答清单导入',
        '在滴答清单网页版打开「设置 → 账号与安全 → 备份与还原」，生成 CSV 备份。选择原文件后先核对识别结果。',
        '选择文件',
      );
      if (!ok || !mounted) return;
    }
    await _run('正在读取文件', (valid) async {
      final text = await _docs.pickText();
      if (text == null || !valid()) return;
      final zone = systemTimezoneId();
      final rec = kind == 'ICS'
          ? await _calendarPreview(text, zone, valid)
          : await _csvPreview(text, zone, kind == '滴答清单', valid);
      if (rec == null || !valid()) return;
      refreshTransfer(ref);
      final lease = store.tasks.ledger.lease;
      if (lease.channel == 's3') {
        ref.read(s3ControllerProvider.notifier).externalCommit(lease);
      }
      if (lease.channel == 'webdav') {
        ref.read(webDavControllerProvider.notifier).externalCommit(lease);
      }
      setState(() {
        _busy = null;
        _writing = false;
      });
      await _result(rec);
    });
  }

  Future<ImportReceipt?> _calendarPreview(
    String text,
    String zone,
    bool Function() valid,
  ) async {
    final file = await _readCalendar(text, zone);
    if (!mounted || !valid()) return null;
    final comparison = store.compareCalendar(file);
    final revision = store.tasks.ledger.revision;
    final name = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => _CalendarPreview(file, comparison)),
    );
    if (!mounted || !valid() || name == null) return null;
    if (name.isEmpty) {
      context.push('/external-calendars');
      return null;
    }
    if (store.tasks.ledger.revision != revision) {
      throw const FormatException('日历已变化，请重新预览');
    }
    return store.addFile(
      file,
      name,
      const Uuid().v4(),
      separate: comparison.matched != null || comparison.uncertain,
    );
  }

  Future<ImportReceipt?> _csvPreview(
    String text,
    String zone,
    bool dida,
    bool Function() valid,
  ) async {
    var mapping = <String, String>{};
    final header = await _readHeader(text);
    if (header.isEmpty) throw const FormatException('文件为空');
    if (!mounted || !valid()) return null;
    final fields =
        header
            .where((r) => r.cells.any((v) => TaskCsv.column(v) == 'title'))
            .firstOrNull
            ?.cells ??
        header.first.cells;
    final index = header.indexWhere((row) => identical(row.cells, fields));
    mapping['@header'] = '$index';
    final recognized = fields
        .map(TaskCsv.column)
        .where(TaskCsv.columns.contains)
        .toList();
    final unknownDida =
        dida &&
        (!TaskCsv.isDidaHeader(fields) ||
            header
                .take(index)
                .any(
                  (row) => row.cells.any(
                    (v) =>
                        RegExp(r'version|版本', caseSensitive: false).hasMatch(v),
                  ),
                ));
    if (!recognized.contains('title') ||
        recognized.toSet().length != recognized.length ||
        unknownDida) {
      final picked = await _mapColumns(
        context,
        fields,
        mapping,
        unrecognized: unknownDida,
      );
      if (picked == null || !valid()) return null;
      mapping = picked;
    }
    while (valid()) {
      final data = await _parseCsv(text, dida, mapping, zone);
      if (!mounted || !valid()) break;
      final plan = store.preview(data, text);
      final projects = store.tasks.listProjects();
      final destination = ref.read(calendarDestinationProvider);
      final result = await Navigator.of(context).push<_Choices>(
        MaterialPageRoute(
          builder: (_) => _CsvPreviewPage(plan, projects, destination),
        ),
      );
      if (!mounted || !valid() || result == null) return null;
      if (result.mapColumns) {
        final picked = await _mapColumns(context, fields, mapping);
        if (!mounted || !valid()) return null;
        if (picked != null) mapping = picked;
        continue;
      }
      setState(() {
        _writing = true;
        _busy = '正在导入任务';
      });
      final path = store.db.location;
      return path == ':memory:'
          ? _commit(store, plan, result)
          : await _writeBatch(path, plan, result);
    }
    return null;
  }

  Future<void> _result(ImportReceipt receipt) async {
    final lease = store.tasks.ledger.lease;
    final rows = store.members(receipt.id);
    final isFile = receipt.kind == 'ICS';
    UndoSummary? preview;
    final previous = receipt.undone ? store.undoSummary(receipt.id) : null;
    final undo = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text('${receipt.kind} · 导入记录')),
          body: SafeArea(
            child: ListView.builder(
              itemCount: rows.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    children: [
                      ListTile(
                        title: Text(
                          receipt.undone
                              ? previous!.explain()
                              : '本机已导入 ${receipt.count} ${isFile ? "组日程" : "个任务"}',
                        ),
                        subtitle: Text(
                          [
                            if (receipt.converted > 0)
                              '其中转换 ${receipt.converted} 项',
                            if (receipt.skipped > 0) '跳过 ${receipt.skipped} 项',
                            if (receipt.invalid > 0)
                              '无法导入 ${receipt.invalid} 项',
                            if (!receipt.undone)
                              '可撤销至 ${isoDate(receipt.created.add(const Duration(days: 30)))}',
                            isFile
                                ? '独立文件日历'
                                : ref.read(calendarDestinationProvider),
                          ].join(' · '),
                        ),
                      ),
                      if (isFile && !receipt.undone)
                        ListTile(
                          title: const Text('管理日历'),
                          trailing: const Icon(Symbols.chevron_right_rounded),
                          onTap: () => context.push('/external-calendars'),
                        ),
                    ],
                  );
                }
                final t = rows[index - 1];
                return ListTile(
                  title: Text(t.title),
                  subtitle: Text(
                    t.deleted
                        ? '已删除'
                        : t.completed
                        ? '已完成'
                        : t.dueDate == null
                        ? '无日期'
                        : isoDate(t.dueDate!),
                  ),
                  onTap: t.deleted ? null : () => showTaskEntry(context, t),
                );
              },
            ),
          ),
          bottomNavigationBar: receipt.undone
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(QhSpacing.md),
                    child: OutlinedButton(
                      onPressed: () async {
                        preview = store.undoSummary(receipt.id);
                        if (await _confirm(
                              context,
                              '撤销本次导入？',
                              '${preview!.explain(preview: true)}\n\n${isFile ? "将移除未修改的文件日历。" : "符合条件的任务会移至最近删除。其他设备需同步后核对。"}',
                              '确认撤销',
                            ) &&
                            context.mounted) {
                          Navigator.pop(context, true);
                        }
                      },
                      child: const Text('撤销本次导入'),
                    ),
                  ),
                ),
        ),
      ),
    );
    if (undo != true || !mounted || store.tasks.ledger.lease != lease) return;
    try {
      store.undo(receipt.id, expected: preview);
    } on FormatException catch (e) {
      _say(e.message);
      return;
    }
    refreshTransfer(ref);
    setState(() {});
    _say(store.undoSummary(receipt.id).explain());
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(transferStoreProvider).history;
    Widget row(
      String title,
      IconData icon,
      VoidCallback onTap, {
      String? subtitle,
    }) => ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: const Icon(Symbols.chevron_right_rounded),
      onTap: _busy == null ? onTap : null,
    );
    return PopScope(
      canPop: !_writing,
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: _writing ? null : () => Navigator.maybePop(context),
          ),
          title: const Text('关联与导入导出'),
          actions: [
            IconButton(
              tooltip: '下载 CSV 示例',
              icon: const Icon(Symbols.description_rounded),
              onPressed: _busy != null
                  ? null
                  : () => _run('正在保存示例', (valid) async {
                      const sample =
                          '\ufeffid,parent_id,title,project,start_date,start_time,deadline,status,priority,note\r\na,,准备出行,旅行,2027-01-12,09:30,2027-01-14,open,high,核对证件\r\nb,a,整理背包,旅行,,,,open,medium,\r\n';
                      final output = await _docs.exportText(
                        suggestedName: 'qinghui-example.csv',
                        content: sample,
                      );
                      if (valid()) {
                        _say(output == null ? '已取消保存' : '已保存 CSV 示例');
                      }
                    }),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: QhSpacing.xxl),
            children: [
              if (_busy != null) ...[
                const LinearProgressIndicator(),
                ListTile(
                  title: Text(_busy!),
                  trailing: _writing
                      ? null
                      : TextButton(
                          onPressed: () => setState(() {
                            _generation++;
                            _busy = null;
                          }),
                          child: const Text('取消'),
                        ),
                ),
              ],
              const QhSettingsSectionTitle('关联应用'),
              QhSectionCard(
                children: [
                  row(
                    '日历',
                    Symbols.calendar_month_rounded,
                    () => context.push('/external-calendars'),
                  ),
                ],
              ),
              const QhSettingsSectionTitle('导入数据'),
              QhSectionCard(
                children: [
                  row(
                    '滴答清单',
                    Symbols.check_circle_rounded,
                    () => _open('滴答清单'),
                  ),
                  row(
                    'CSV 文件',
                    Symbols.table_chart_rounded,
                    () => _open('CSV'),
                  ),
                  row('日历文件（ICS）', Symbols.event_rounded, () => _open('ICS')),
                ],
              ),
              const QhSettingsSectionTitle('导出数据'),
              QhSectionCard(
                children: [
                  row('导出任务', Symbols.download_rounded, () => _export(false)),
                  row(
                    '导出日历',
                    Symbols.calendar_today_rounded,
                    () => _export(true),
                  ),
                ],
              ),
              if (history.isNotEmpty) ...[
                const QhSettingsSectionTitle('最近导入'),
                QhSectionCard(
                  children: [
                    for (final r in history)
                      row(
                        '${r.kind} · ${r.count} 项',
                        Symbols.history_rounded,
                        () => _result(r),
                        subtitle:
                            '${isoDate(r.created)}${r.undone ? " · 已处理撤销" : ""}',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _export(bool calendar) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => _ExportPage(calendar)));
  }
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

// Isolate closures defined inside a State method can capture the navigator,
// platform dispatchers and SQLite handles through that method's shared scope.
Future<List<CsvRow>> _readHeader(String text) =>
    Isolate.run(() => readCsv(text).take(20).toList());
Future<FileCalendar> _readCalendar(String text, String zone) =>
    Isolate.run(() => IcsCodec.parse(text, zone: zone));

Future<CsvPreview> _parseCsv(
  String text,
  bool dida,
  Map<String, String> mapping,
  String zone,
) => Isolate.run(
  () => TaskCsv.parse(text, dida: dida, mapping: mapping, zone: zone),
);
ImportReceipt _commit(TransferStore store, ImportPlan plan, _Choices options) =>
    store.commit(
      plan,
      convert: options.convert,
      keepDuplicates: options.keepDuplicates,
      mute: options.mute,
      projectId: options.projectId,
    );
Future<ImportReceipt> _writeBatch(
  String path,
  ImportPlan plan,
  _Choices options,
) => Isolate.run(() {
  final db = QhDatabase.open(path);
  try {
    return _commit(TransferStore(db), plan, options);
  } finally {
    db.close();
  }
});
