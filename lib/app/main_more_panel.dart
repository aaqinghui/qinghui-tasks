// Bottom navigation overflow lives above the existing bar, within the shell.
// One controller owns both the scrim and the sheet, including reverse drags.
// The visible page remains mounted while the menu is open.
part of 'app_shell.dart';

/// A transient overflow menu; it never owns navigation history or a tab ID.
class MainMorePanel extends StatefulWidget {
  const MainMorePanel({
    super.key,
    required this.tabs,
    required this.active,
    required this.dismiss,
    required this.edit,
    required this.choose,
  });
  final List<MainTab> tabs;
  final MainTab active;
  final VoidCallback dismiss, edit;
  final ValueChanged<MainTab> choose;
  @override
  State<MainMorePanel> createState() => MainMorePanelState();
}

/// Allows the persistent More button to dismiss the mounted sheet.
class MainMorePanelState extends State<MainMorePanel>
    with SingleTickerProviderStateMixin {
  late final slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: QhMotionMs.sheetMs),
  );
  final sheet = GlobalKey();
  bool closing = false;
  @override
  void initState() {
    super.initState();
    slide.forward();
  }

  @override
  void dispose() {
    slide.dispose();
    super.dispose();
  }

  Future<void> close() async {
    if (closing) return;
    closing = true;
    if (!MediaQuery.disableAnimationsOf(context)) await slide.reverse();
    if (mounted) widget.dismiss();
  }

  Widget _entry(BuildContext context, MainTab tab, double width) {
    final p = QhPalette.of(context);
    final selected = tab == widget.active;
    final color = selected ? p.primary : p.mutedStrong;
    final focused = widget.tabs.contains(widget.active)
        ? widget.active
        : widget.tabs.first;
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        selected: selected,
        child: QhButtonMotion(
          icon: true,
          child: InkWell(
            autofocus: tab == focused,
            onTap: () => widget.choose(tab),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: QhSpacing.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: QhControl.bottomIndicatorWidth,
                    height: QhControl.bottomIndicatorHeight,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? p.primarySoft : null,
                      borderRadius: BorderRadius.circular(QhRadii.pill),
                    ),
                    child: Icon(
                      QhBottomBar.iconFor(tab),
                      color: color,
                      size: QhControl.bottomBarIcon,
                    ),
                  ),
                  const SizedBox(height: QhSpacing.xxs),
                  Text(
                    tab.title,
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, int columns) => SafeArea(
    bottom: false,
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.lg,
            QhSpacing.xs,
            QhSpacing.xs,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '更多',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton(onPressed: widget.edit, child: const Text('编辑')),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: QhSpacing.md),
            child: LayoutBuilder(
              builder: (context, box) => SizedBox(
                width: box.maxWidth,
                child: Wrap(
                  children: [
                    for (final tab in widget.tabs)
                      _entry(context, tab, box.maxWidth / columns),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = QhPalette.of(context);
    final instant = MediaQuery.disableAnimationsOf(context);
    final size = MediaQuery.sizeOf(context);
    final text = MediaQuery.textScalerOf(context).scale(14);
    final columns =
        (size.width / (text * 3.5).clamp(QhControl.minTouch, double.infinity))
            .floor()
            .clamp(1, 5);
    final motion = instant
        ? const AlwaysStoppedAnimation<double>(1)
        : slide.view;
    return Stack(
      fit: StackFit.expand,
      children: [
        FadeTransition(
          opacity: motion.drive(
            CurveTween(
              curve: const Interval(0, QhMotionMs.scrimMs / QhMotionMs.sheetMs),
            ),
          ),
          child: ModalBarrier(
            color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.24),
            dismissible: true,
            onDismiss: close,
            semanticsLabel: '收起更多',
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(motion),
            child: GestureDetector(
              onVerticalDragStart: (_) {
                closing = false;
                slide.stop();
              },
              onVerticalDragUpdate: (d) {
                final height = sheet.currentContext?.size?.height ?? 1;
                slide.value = (slide.value - d.delta.dy / height).clamp(0, 1);
              },
              onVerticalDragCancel: () => slide.forward(),
              onVerticalDragEnd: (d) {
                if (slide.value < .7 ||
                    (d.primaryVelocity ?? 0) >
                        QhControlPolicy.gesturesDrawerFling) {
                  close();
                } else {
                  slide.forward();
                }
              },
              child: Material(
                key: sheet,
                color: p.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(QhRadii.sheet),
                ),
                clipBehavior: Clip.antiAlias,
                child: _content(context, columns),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
