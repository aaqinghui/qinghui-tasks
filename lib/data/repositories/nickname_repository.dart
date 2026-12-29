// This preference belongs to the local dataset. A missing value differs
// from an explicit reset. Only the active, opted-in destination receives edits.
// The v1 record lives in the existing transactional sync ledger.
import 'dart:convert';
import 'package:characters/characters.dart';
import 'package:uuid/uuid.dart';
import 'task_repository.dart';

class NicknameRepository {
  NicknameRepository(this.repo);
  final TaskRepository repo;
  static const key = 'profile.nickname';
  static const maxLength = 32;
  String? get value => repo.ledger.get(key, 'value');
  String? get change => repo.ledger.get(key, 'edit');
  void grant(String source, bool yes) {
    final ledger = repo.ledger;
    if (ledger.lease.source != source ||
        source.isEmpty ||
        yes && !ledger.active) {
      throw const FormatException('同步位置已变化');
    }
    repo.runInTransaction(() {
      if (enabled(source) == yes) return;
      ledger.revokeNickname(source);
      if (yes) {
        ledger.put(source, 'nick.grant', const Uuid().v4());
        ledger.put(source, 'nick.first', 'true');
      }
    });
  }

  List<String> choices(String source) {
    final raw = repo.ledger.get(source, 'nick.conflict');
    if (raw == null) return [];
    return List<String>.from(jsonDecode(raw)['values']);
  }

  void choose(String source, String name, String expected) {
    final ledger = repo.ledger;
    if (ledger.lease.source != source ||
        !ledger.active ||
        !enabled(source) ||
        ledger.get(source, 'nick.conflict') != expected) {
      throw const FormatException('内容已变化，请重新核对');
    }
    final conflict = jsonDecode(expected);
    if (conflict['local'] != value || !choices(source).contains(name)) {
      throw const FormatException('内容已变化，请重新核对');
    }
    repo.runInTransaction(() {
      ledger.put(
        source,
        'nick.choice',
        jsonEncode({
          'value': name,
          'clock': conflict['clock'],
          'local': value,
          'missing': conflict['missing'],
          'invalid': conflict['invalid'],
        }),
      );
    });
  }

  bool enabled(String source) =>
      source.isNotEmpty && repo.ledger.get(source, 'nick.grant') != null;
  static bool valid(String name) =>
      utf8.encode(name).length <= 1024 &&
      name.trim() == name &&
      name.characters.length <= maxLength &&
      !RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]').hasMatch(name);
  void edit(String input, {bool imported = false}) {
    final name = input.trim();
    if (!valid(name)) throw const FormatException('昵称限 32 个字符，请使用单行文字');
    final ledger = repo.ledger, source = ledger.lease.source;
    if (!imported && (value ?? '') == name) return;
    repo.runInTransaction(() {
      ledger.put(key, 'value', name);
      final id = const Uuid().v4();
      ledger.put(key, 'edit', id);
      if (imported) {
        ledger.revokeNickname(source);
      } else if (enabled(source)) {
        ledger.put(source, 'nick.choice', null);
        ledger.put(source, 'nick.conflict', null);
        ledger.put(
          source,
          'nick.pending',
          jsonEncode({'id': id, 'value': name}),
        );
      }
    });
  }
}
