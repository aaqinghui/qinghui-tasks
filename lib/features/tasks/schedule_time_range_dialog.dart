// Joint wall-clock editor, matching QhTimeRangePickerDialog in Android QhPickers.kt.
// The parent owns calendar days. A negative clock difference is valid only
// when an explicit later end date covers it.
// CPF 3.44 still ships these controls through the Flutter compatibility library.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:qinghui_tasks/design/material.dart';

import '../../design/generated/qh_tokens.dart';
import '../../domain/services/local_date.dart';

Future<(int, int)?> showScheduleRangeDialog(
  BuildContext context,
  int from,
  int until,
  int days,
) {
  Widget clock(String label, int value, ValueChanged<int> onChange) => Column(
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      SizedBox(
        height: QhControl.minTouch * 3,
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.time,
          use24hFormat: true,
          initialDateTime: DateTime(2000, 1, 1, value ~/ 60, value % 60),
          onDateTimeChanged: (t) => onChange(t.hour * 60 + t.minute),
        ),
      ),
    ],
  );
  return showDialog<(int, int)>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final minutes = days * Duration.minutesPerDay + until - from;
        return AlertDialog(
          title: const Text('选择时间段'),
          scrollable: true,
          content: SizedBox(
            width: QhControl.menuMaxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                clock('开始', from, (v) => update(() => from = v)),
                clock('结束', until, (v) => update(() => until = v)),
                Text(
                  minutes <= 0
                      ? '结束时间需晚于开始时间'
                      : '${formatWallTime(from)} – ${formatWallTime(until)} · ${minutes ~/ 60}小时${minutes % 60}分钟',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: minutes <= 0
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.primary,
                  ),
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
              onPressed: minutes > 0
                  ? () => Navigator.pop(context, (from, until))
                  : null,
              child: const Text('完成'),
            ),
          ],
        );
      },
    ),
  );
}
