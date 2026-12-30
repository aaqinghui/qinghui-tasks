// Foreground startup gate. Do not start a task provider, sync session or
// reminder refresh until legacy data is protected. Raw SQLite exceptions may
// contain user text, so only display messages authored by the migration layer.
import 'dart:async';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:sqlite3/sqlite3.dart';

import '../data/backup/legacy_payload.dart';
import '../data/backup/legacy_upgrade.dart';
import '../design/generated/qh_tokens.dart';
import '../design/material.dart';
import '../design/qh_theme.dart';
import '../domain/services/system_timezone.dart';
import '../platform/document_gateway.dart';
import '../platform/legacy_paths.dart';

void _show(Widget child) => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: QhTheme.light(),
    darkTheme: QhTheme.dark(),
    home: child,
  ),
);

Future<LegacyResult> _run(LegacyUpgrade upgrade, String? zone) =>
    Isolate.run(() {
      configureSystemTimezone(zone);
      return upgrade.run();
    });

Future<bool> _export(LegacyUpgrade upgrade) async {
  final text = await Isolate.run(upgrade.exportSnapshot);
  return await const DocumentGateway().exportText(
        suggestedName: 'qinghui-native-backup.json',
        content: text,
      ) !=
      null;
}

/// Continue only on success or an explicit decision to keep existing data.
Future<void> prepareLegacy(String destination, String? zone) async {
  while (true) {
    final next = Completer<void>();
    final timer = Timer(
      const Duration(milliseconds: 400),
      () => _show(
        const Scaffold(
          body: SafeArea(child: Center(child: Text('正在备份并核对旧版数据…'))),
        ),
      ),
    );
    try {
      final upgrade = await nativeUpgradePaths(destination);
      final result = await _run(upgrade, zone);
      if (result != LegacyResult.existing) return;
      _show(
        LegacyNotice(
          key: UniqueKey(),
          message:
              '检测到两份数据，已保留旧版副本。继续后只使用现有数据，不会自动合并。可先导出旧版个人备份，在“同步与备份”中核对后导入。请妥善保管导出的明文文件。',
          onExport: () => _export(upgrade),
          onContinue: () {
            upgrade.keepExisting();
            next.complete();
          },
        ),
      );
      timer.cancel();
      await next.future;
      return;
    } catch (error) {
      final message = switch (error) {
        LegacyDataError() => error.message,
        SqliteException(resultCode: 5 || 6) => '旧版数据正在使用，请稍后重试。',
        _ => '暂时无法读取或核对数据，请检查设备存储空间后重试。',
      };
      // A diagnostic must not contain database paths, SQL, or task values.
      final code = switch (error) {
        LegacyDataError() => 'native-format',
        SqliteException() => 'sqlite-${error.resultCode}',
        PlatformException() || MissingPluginException() => 'host',
        FormatException() => 'decode',
        _ => 'verify',
      };
      _show(
        LegacyNotice(
          key: UniqueKey(),
          diagnostic: code,
          message: '$message\n\n未覆盖旧数据。请勿卸载或清除应用数据。',
          onContinue: () => next.complete(),
        ),
      );
    } finally {
      timer.cancel();
    }
    await next.future;
  }
}

/// One retry for a failed attempt. Only two known stores permit continuing.
class LegacyNotice extends StatefulWidget {
  const LegacyNotice({
    super.key,
    required this.message,
    required this.onContinue,
    this.onExport,
    this.diagnostic = 'verify',
  });
  final String message;
  final String diagnostic;
  final VoidCallback onContinue;
  final Future<bool> Function()? onExport;
  @override
  State<LegacyNotice> createState() => _LegacyNoticeState();
}

class _LegacyNoticeState extends State<LegacyNotice> {
  bool _busy = false;
  String? _feedback;
  Future<void> _exportBackup() async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      final saved = await widget.onExport!();
      _feedback = saved ? '已导出旧版个人备份' : '已取消导出';
    } catch (_) {
      _feedback = '无法导出，旧版副本仍在本机。';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _copyDiagnostic() async {
    try {
      await Clipboard.setData(
        ClipboardData(
          text:
              '清辉清单 · 旧版升级 · ${defaultTargetPlatform.name} · ${widget.diagnostic}',
        ),
      );
      if (mounted) setState(() => _feedback = '已复制诊断信息');
    } catch (_) {
      if (mounted) setState(() => _feedback = '无法复制诊断信息');
    }
  }

  void _continue() {
    if (_busy) return;
    setState(() {
      _busy = true;
    });
    try {
      widget.onContinue();
    } catch (_) {
      setState(() {
        _busy = false;
        _feedback = '无法保存选择，请重试。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.onExport != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(QhSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  existing ? '已保留两份数据' : '升级已暂停',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: QhSpacing.md),
                Text(widget.message),
                const SizedBox(height: QhSpacing.lg),
                if (existing)
                  OutlinedButton(
                    onPressed: _busy ? null : _exportBackup,
                    child: const Text('导出旧版个人备份'),
                  ),
                if (!existing)
                  TextButton(
                    onPressed: _busy ? null : _copyDiagnostic,
                    child: const Text('复制诊断信息'),
                  ),
                if (_feedback != null)
                  Semantics(liveRegion: true, child: Text(_feedback!)),
                const SizedBox(height: QhSpacing.xs),
                FilledButton(
                  onPressed: _busy ? null : _continue,
                  child: Text(existing ? '继续使用现有数据' : '重试'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
