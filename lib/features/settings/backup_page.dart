// The personal backup page previews a file before applying selected sections.
// Nickname, navigation and matrix choices remain independent during restore.
// BackupService validates the payload and owns the import transaction.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/navigation_controller.dart';
import '../../application/organizer_controller.dart';
import '../../data/repositories/nickname_repository.dart';
import '../../application/habit_controller.dart';
import '../../application/task_controller.dart';
import '../../application/desktop_controller.dart';
import '../../application/transfer_controller.dart';
import '../../data/backup/backup_service.dart';
import '../../data/repositories/task_repository.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../platform/document_gateway.dart';
import '../../platform/native_identity.dart';

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  final _fileIds = <String>{};
  bool _working = false;
  bool _history = true;
  bool _nickname = false;
  bool _text = false;
  bool _notes = false, _prefs = false, _navigation = false;
  String _message = '';
  bool _error = false;

  Future<void> _export() async {
    if (_working) return;
    setState(() {
      _working = true;
      _message = '';
      _error = false;
    });
    try {
      final service = BackupService(ref.read(taskRepositoryProvider));
      final json = service.exportJson(
        fileIds: _fileIds,
        includeHistory: _history,
        includeNickname: _nickname,
        includeHistoryText: _history && _text,
        includeHabitNotes: _notes,
        includeHabitPreferences: _prefs,
        includeNavigation: _navigation,
      );
      final now = DateTime.now();
      final name =
          'qinghui-tasks-${now.year}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}.json';
      final target = await const DocumentGateway().exportText(
        suggestedName: name,
        content: json,
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _message = target == null ? '已取消导出' : '备份已导出：$target';
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = true;
        _message = error.toString();
      });
    }
  }

  Future<void> _import() async {
    if (_working) return;
    setState(() {
      _working = true;
      _message = '';
      _error = false;
    });
    try {
      final raw = await const DocumentGateway().pickText();
      if (raw == null) {
        if (mounted) {
          setState(() {
            _working = false;
            _message = '已取消导入';
          });
        }
        return;
      }
      final service = BackupService(ref.read(taskRepositoryProvider));
      final preview = service.decode(raw);
      if (!mounted) return;
      bool restorePreferences = false,
          restoreNickname = false,
          restoreNavigation = false;
      bool restoreMatrix = true, duplicateMatrix = false;
      String? matrixIssue;
      if (preview.matrix != null) {
        try {
          service.importJson(raw, save: false);
        } on BackupException catch (e) {
          matrixIssue = e.message;
          restoreMatrix = false;
        }
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('导入个人备份？'),
          scrollable: true,
          content: StatefulBuilder(
            builder: (ctx, change) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '文件包含 ${preview.tasks.length} 个任务。'
                  '${preview.calendars.isEmpty ? "" : "另含 ${preview.calendars.length} 个文件日历，同标识的日历会跳过，恢复后不自动同步。"}'
                  '${preview.history == null ? '' : '含 ${preview.history!.events.length} 条动态和 ${preview.history!.texts.length} 份历史文字。'}'
                  '${preview.habits.count == 0 ? '' : '另有 ${preview.habits.count} 个习惯、${preview.habits.records} 条打卡、${preview.habits.notes} 篇日志，其中 ${preview.habits.duplicates} 个习惯已存在。日志另行授权后才会同步。'}'
                  '相同 ID 会跳过，新数据将在本机排队等待同步。',
                ),
                if (preview.nickname != null)
                  CheckboxListTile(
                    title: Text(
                      preview.nickname!.isEmpty
                          ? '清空本机昵称'
                          : '恢复昵称「${preview.nickname}」',
                    ),
                    subtitle: const Text('恢复后需重新开启昵称同步'),
                    value: restoreNickname,
                    onChanged: (v) => change(() => restoreNickname = v == true),
                  ),
                if (preview.navigation case final nav?)
                  CheckboxListTile(
                    title: const Text('恢复主导航'),
                    subtitle: Text(
                      '${nav.mode == BottomMode.more ? "更多模式" : "横向滑动"} · ${nav.tabs.map((t) => t.title).join("、")}',
                    ),
                    value: restoreNavigation,
                    onChanged: (v) =>
                        change(() => restoreNavigation = v == true),
                  ),
                if (preview.matrix != null) ...[
                  if (matrixIssue != null) Text(matrixIssue),
                  CheckboxListTile(
                    title: Text('导入矩阵方案（${preview.matrix!.profiles.length} 套）'),
                    subtitle: Text(
                      '备份使用「${preview.matrix!.active['name']}」，已有方案时保留本机选择',
                    ),
                    value: restoreMatrix,
                    onChanged: matrixIssue != null
                        ? null
                        : (v) => change(() => restoreMatrix = v == true),
                  ),
                  if (restoreMatrix)
                    CheckboxListTile(
                      title: const Text('同名或同标识冲突时另存'),
                      value: duplicateMatrix,
                      onChanged: (v) =>
                          change(() => duplicateMatrix = v == true),
                    ),
                ],
                if (preview.habits.rows.any((f) => f.type == 'setting'))
                  CheckboxListTile(
                    title: const Text('恢复习惯显示偏好'),
                    subtitle: restoreNavigation
                        ? const Text('习惯位置以主导航为准')
                        : null,
                    value: restorePreferences,
                    onChanged: (v) =>
                        change(() => restorePreferences = v == true),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('导入'),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        if (mounted) {
          setState(() {
            _working = false;
            _message = '已取消导入';
          });
        }
        return;
      }
      late BackupImportResult result;
      await ref.read(desktopControllerProvider.notifier).importWithProtection(
        () {
          if (!mounted) return false;
          result = service.importJson(
            raw,
            restoreHabitPreferences: restorePreferences,
            restoreNickname: restoreNickname,
            restoreNavigation: restoreNavigation,
            restoreMatrix: restoreMatrix,
            duplicateMatrix: duplicateMatrix,
          );
          final changed =
              result.imported > 0 ||
              result.importedHabits > 0 ||
              result.habitSettings > 0 ||
              result.navigationChanged ||
              result.matrixChanged;
          if (changed) {
            ref.read(nativeIdentityProvider.notifier).rotateForNewDataSpace();
          }
          return changed;
        },
      );
      if (!mounted) return;
      ref.read(appPreferencesProvider.notifier).refreshNavigation();
      ref.read(habitRevisionProvider.notifier).refresh();
      ref.read(taskControllerProvider.notifier).refresh();
      ref.read(organizerControllerProvider.notifier).refresh();
      ref.invalidate(fileCalendarsProvider);
      if (!mounted) return;
      setState(() {
        _working = false;
        final navOnly =
            restoreNavigation &&
            preview.navigation != null &&
            preview.tasks.isEmpty &&
            preview.calendars.isEmpty &&
            preview.habits.count == 0;
        _message = navOnly
            ? ''
            : '已导入 ${result.imported} 个任务，跳过 ${result.skipped} 个已存在任务';
        if (restoreNavigation && preview.navigation != null) {
          if (!navOnly) _message += '。';
          _message += result.navigationChanged ? '已恢复主导航' : '主导航与本机一致';
        }
        if (preview.matrix != null) {
          _message += restoreMatrix
              ? '。矩阵新增 ${result.matrixAdded} 套，跳过 ${result.matrixSkipped} 套${result.matrixChanged ? '，已更新' : '，原选择不变'}'
              : '。未导入矩阵方案';
        }
        if (preview.calendars.isNotEmpty) {
          _message +=
              '。导入 ${result.importedCalendars} 个文件日历，跳过 ${preview.calendars.length - result.importedCalendars} 个';
        }
        if (preview.habits.count > 0) {
          _message +=
              '。导入 ${result.importedHabits} 个习惯，跳过 ${result.skippedHabits} 个';
        }
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = true;
        _message = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('个人备份'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.sm,
          QhSpacing.md,
          QhSpacing.xxl,
        ),
        children: [
          Material(
            color: palette.surface,
            borderRadius: BorderRadius.circular(QhRadii.lg),
            child: Padding(
              padding: const EdgeInsets.all(QhSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (NicknameRepository(
                        ref.read(taskRepositoryProvider),
                      ).value !=
                      null)
                    SwitchListTile(
                      title: const Text('包含昵称'),
                      value: _nickname,
                      onChanged: _working
                          ? null
                          : (v) => setState(() => _nickname = v),
                    ),
                  SwitchListTile(
                    title: const Text('包含操作记录'),

                    value: _history,
                    onChanged: _working
                        ? null
                        : (v) => setState(() {
                            _history = v;
                            _text = false;
                          }),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('包含主导航'),
                    value: _navigation,
                    onChanged: _working
                        ? null
                        : (v) => setState(() => _navigation = v == true),
                  ),
                  if (_history)
                    SwitchListTile(
                      title: const Text('包含历史文字'),
                      subtitle: const Text('备份可能包含你已删改的内容'),
                      value: _text,
                      onChanged: _working
                          ? null
                          : (v) => setState(() => _text = v),
                    ),
                  if (ref
                      .watch(habitRepositoryProvider)
                      .rows('habit')
                      .isNotEmpty) ...[
                    const Text('含习惯及打卡记录的备份需要支持习惯的版本才能恢复。'),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _notes,
                      title: const Text('包含习惯日志（明文）'),
                      onChanged: _working
                          ? null
                          : (v) => setState(() => _notes = v == true),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _prefs,
                      title: const Text('包含习惯显示偏好'),
                      onChanged: _working
                          ? null
                          : (v) => setState(() => _prefs = v == true),
                    ),
                  ],
                  for (final file in ref.watch(fileCalendarsProvider))
                    CheckboxListTile(
                      title: Text('包含日历「${file.name}」'),
                      subtitle: const Text('包含日程正文，需要新版清辉恢复'),
                      value: _fileIds.contains(file.id),
                      onChanged: _working
                          ? null
                          : (v) => setState(() {
                              if (v == true) {
                                _fileIds.add(file.id);
                              } else {
                                _fileIds.remove(file.id);
                              }
                            }),
                    ),
                  FilledButton.icon(
                    onPressed: _working ? null : _export,
                    icon: const Icon(Symbols.file_upload_rounded, size: 19),
                    label: const Text('导出备份'),
                  ),
                  const SizedBox(height: QhSpacing.xs),
                  OutlinedButton.icon(
                    onPressed: _working ? null : _import,
                    icon: const Icon(Symbols.file_download_rounded, size: 19),
                    label: const Text('从备份导入'),
                  ),
                ],
              ),
            ),
          ),
          if (_working)
            const Padding(
              padding: EdgeInsets.only(top: QhSpacing.lg),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_message.isNotEmpty) ...[
            const SizedBox(height: QhSpacing.md),
            Container(
              padding: const EdgeInsets.all(QhSpacing.sm),
              decoration: BoxDecoration(
                color: _error ? palette.redSoft : palette.greenSoft,
                borderRadius: BorderRadius.circular(QhRadii.md),
              ),
              child: Text(
                _message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: _error ? palette.highRed : palette.green,
                ),
              ),
            ),
          ],
          const SizedBox(height: QhSpacing.lg),
          Text(
            'Android 使用系统文件选择器；iOS、鸿蒙及无头平台尚未接入原生适配时，本页会明确提示不可用。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
          ),
        ],
      ),
    );
  }
}
