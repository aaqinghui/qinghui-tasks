// Validates and replays native intents under the original receipt transaction.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskNativeCommands on TaskRepository {
  NativeCommandResult _implApplyNativeCommand({
    required String commandId,
    required String type,
    required String taskId,
    required int? expectedVersion,
    required int issuedAt,
    String? occurrenceDate,
    String definitionKey = '',
  }) {
    final payloadHash =
        '$type:$taskId:$occurrenceDate:$definitionKey:$expectedVersion:$issuedAt';
    return withHistoryContext(
      () {
        final existing = _db.select(
          'SELECT payload_hash, result_json FROM command_receipts WHERE command_id = ?',
          [commandId],
        );
        if (existing.isNotEmpty) {
          if (existing.single['payload_hash'] != payloadHash) {
            throw const NativeCommandConflictException('命令 ID 对应的内容不一致');
          }
          return NativeCommandResult.fromJson(
            jsonDecode(existing.single['result_json'] as String)
                as Map<String, dynamic>,
          );
        }

        final task = findById(taskId);
        NativeCommandResult result;
        if (task == null || task.deleted || task.purged) {
          result = const NativeCommandResult(
            status: 'rejected',
            reason: '任务已删除或不存在',
          );
        } else if (type == 'complete') {
          if (task.repeats && occurrenceDate == null) {
            result = const NativeCommandResult(
              status: 'rejected',
              reason: '重复任务缺少实例日期',
            );
          } else if (task.repeats &&
              (occurrenceDate == null || !_isIsoDate(occurrenceDate))) {
            result = const NativeCommandResult(
              status: 'rejected',
              reason: '重复实例参数无效',
            );
          } else if (task.repeats && definitionKey.isEmpty) {
            result = const NativeCommandResult(
              status: 'stale',
              reason: '旧提醒缺少任务规则版本',
            );
          } else if (task.repeats &&
              definitionKey != taskOccurrenceKeyFor(task, occurrenceDate)) {
            result = const NativeCommandResult(
              status: 'stale',
              reason: '重复任务规则已经变化',
            );
          } else if (task.repeats) {
            final date = occurrenceDate!;
            // The parent can be closed while a single day was explicitly reopened.
            // Only this occurrence's revision matters when two days are tapped.
            final occurrence = RecurrenceProjector.occurrenceAt(
              task,
              parseIsoDate(date)!,
            );
            if (occurrence == null || !occurrence.isOpen) {
              result = const NativeCommandResult(
                status: 'stale',
                reason: '该次任务已变化',
              );
            } else {
              final updated = setOccurrenceCompleted(task.id, date, true);
              result = NativeCommandResult(
                status: 'applied',
                taskId: updated.id,
                version: updated.version,
              );
            }
          } else if (occurrenceDate != null) {
            result = const NativeCommandResult(
              status: 'rejected',
              reason: '非重复任务不接受实例日期',
            );
          } else if (expectedVersion != null &&
              task.version != expectedVersion) {
            result = const NativeCommandResult(
              status: 'stale',
              reason: '任务已经变化',
            );
          } else {
            final updated = task.completed ? task : setCompleted(task.id, true);
            result = NativeCommandResult(
              status: 'applied',
              taskId: updated.id,
              version: updated.version,
            );
          }
        } else if (type == 'snooze') {
          result = expectedVersion != null && task.version != expectedVersion
              ? const NativeCommandResult(status: 'stale', reason: '任务已经变化')
              : NativeCommandResult(status: 'applied', taskId: task.id);
        } else {
          result = const NativeCommandResult(
            status: 'rejected',
            reason: '不支持的命令',
          );
        }

        _db.execute(
          'INSERT INTO command_receipts(command_id, payload_hash, result_json, created_at) VALUES (?, ?, ?, ?)',
          [
            commandId,
            payloadHash,
            jsonEncode(result.toJson()),
            _clock().toUtc().millisecondsSinceEpoch,
          ],
        );
        return result;
      },
      source: 'native',
      issuedAt: issuedAt > 0 && issuedAt <= _clock().millisecondsSinceEpoch
          ? DateTime.fromMillisecondsSinceEpoch(issuedAt, isUtc: true)
          : null,
    );
  }

  bool _isIsoDate(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
    final parsed = DateTime.tryParse(value);
    return parsed != null && isoDate(parsed) == value;
  }
}
