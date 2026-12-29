// The user's own display name and the current sync connection are separate.
// Neither the avatar nor its editor reads a provider account identifier.
// A cancelled sheet never issues a repository command.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../application/sync_overview.dart';
import '../../application/task_controller.dart';
import '../../data/repositories/nickname_repository.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';

class ProfileHeader extends ConsumerWidget {
  const ProfileHeader({super.key, required this.onSync, required this.focus});
  final VoidCallback onSync;
  final FocusNode focus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context), text = Theme.of(context).textTheme;
    final name = ref.watch(nicknameProvider),
        overview = ref.watch(syncOverviewProvider);
    void edit() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: qhSheetMotion(context),
      builder: (_) => _NicknameSheet(name),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
      child: Row(
        children: [
          ExcludeSemantics(
            child: InkWell(
              excludeFromSemantics: true,
              canRequestFocus: false,
              customBorder: const CircleBorder(),
              onTap: edit,
              child: const _Portrait(),
            ),
          ),
          const SizedBox(width: QhSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  key: const ValueKey('settings-identity-row'),
                  onTap: edit,
                  borderRadius: BorderRadius.circular(QhRadii.row),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: QhControl.minTouch,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            name.isEmpty ? '设置昵称' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleLarge,
                          ),
                        ),
                        const SizedBox(width: QhSpacing.xs),
                        Icon(
                          Symbols.edit_rounded,
                          size: QhSpacing.md,
                          color: palette.mutedStrong,
                          semanticLabel: '编辑昵称',
                        ),
                      ],
                    ),
                  ),
                ),
                InkWell(
                  onTap: onSync,
                  focusNode: focus,
                  borderRadius: BorderRadius.circular(QhRadii.row),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: QhControl.minTouch,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            overview.summary,
                            style: text.bodyMedium?.copyWith(
                              color: overview.failed
                                  ? palette.highRed
                                  : palette.mutedStrong,
                            ),
                          ),
                        ),
                        Icon(
                          Symbols.chevron_right_rounded,
                          color: palette.mutedStrong,
                          size: QhSpacing.lg,
                          semanticLabel: '同步与备份',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Portrait extends StatelessWidget {
  const _Portrait();
  @override
  Widget build(BuildContext context) => ClipOval(
    child: CustomPaint(
      size: const Size.square(QhControl.minTouch + QhSpacing.sm),
      painter: _Landscape(QhPalette.of(context)),
    ),
  );
}

class _Landscape extends CustomPainter {
  _Landscape(this.p);
  final QhPalette p;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final paint = Paint()..color = p.primarySoft;
    c.drawRect(Offset.zero & s, paint);
    c.drawCircle(Offset(.67 * w, .31 * h), .15 * w, paint..color = p.surface);
    final hills = Path()
      ..moveTo(0, h * .58)
      ..quadraticBezierTo(w * .33, h * .23, w * .57, h * .51)
      ..lineTo(w, h * .4)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    c.drawPath(
      hills,
      paint..color = Color.lerp(p.primarySoft, p.primary, .38)!,
    );
    c.drawPath(
      Path()
        ..moveTo(0, h * .52)
        ..quadraticBezierTo(w * .38, h * .75, w, h * .53)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint..color = Color.lerp(p.primarySoft, p.primary, .68)!,
    );
    c.drawPath(
      Path()
        ..moveTo(0, h * .82)
        ..quadraticBezierTo(w * .3, h * .8, w * .55, h * .65)
        ..lineTo(w, h * .48)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint..color = p.primary,
    );
  }

  @override
  bool shouldRepaint(_Landscape old) => p != old.p;
}

class _NicknameSheet extends ConsumerStatefulWidget {
  const _NicknameSheet(this.name);
  final String name;
  @override
  ConsumerState<_NicknameSheet> createState() => _NicknameSheetState();
}

class _NicknameSheetState extends ConsumerState<_NicknameSheet> {
  late final input = TextEditingController(text: widget.name);
  String? error;
  late String baseline = widget.name;
  bool stale = false;
  bool saved = false;
  String get current =>
      NicknameRepository(ref.read(taskRepositoryProvider)).value ?? '';
  void reload() {
    setState(() {
      baseline = current;
      input.text = baseline;
      stale = false;
      error = null;
    });
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void save() {
    if (saved || !input.value.composing.isCollapsed) return;
    try {
      final previous = current;
      if (previous != baseline || stale) {
        setState(() {
          stale = true;
          error = '昵称已更新，请先载入最新昵称';
        });
        return;
      }
      ref.read(nicknameProvider.notifier).save(input.text);
      saved = true;
      if (previous != input.text.trim()) HapticFeedback.selectionClick();
      Navigator.of(context).pop();
    } on FormatException catch (e) {
      setState(() => error = e.message);
    } catch (_) {
      setState(() => error = '保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        MediaQuery.viewInsetsOf(context).bottom + QhSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              Text('编辑昵称', style: Theme.of(context).textTheme.titleMedium),
              TextButton(onPressed: save, child: const Text('保存')),
            ],
          ),
          const _Portrait(),
          const SizedBox(height: QhSpacing.md),
          if (stale) TextButton(onPressed: reload, child: const Text('载入最新昵称')),
          TextField(
            key: const ValueKey('nickname-input'),
            controller: input,
            autofocus: true,
            onSubmitted: (_) => save(),
            decoration: InputDecoration(
              hintText: '设置昵称',
              errorText: error,
              suffixIcon: IconButton(
                tooltip: '清空昵称',
                onPressed: input.clear,
                icon: const Icon(Symbols.close_rounded),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
