// A local-only sample for inspecting both navigation layouts and the
// production overflow panel without creating a database or starting sync.
// The left drawer demonstrates the root page versus edge-only gesture.
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';

/// Isolated navigation sample for the component gallery.
class NavigationGallery extends StatefulWidget {
  const NavigationGallery({super.key});
  @override
  State<NavigationGallery> createState() => _NavigationGalleryState();
}

class _NavigationGalleryState extends State<NavigationGallery> {
  BottomMode mode = BottomMode.more;
  MainTab selected = MainTab.tasks;
  final tabs = MainTab.values.toList();
  bool open = false;
  void choose(MainTab tab) => setState(() {
    open = false;
    selected = tab;
  });
  @override
  Widget build(BuildContext context) {
    final layout = NavigationLayout(tabs, mode);
    return PopScope(
      canPop: !open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) choose(selected);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          title: Text(selected.title),
          actions: [
            Builder(
              builder: (ctx) => IconButton(
                tooltip: '打开清单导航',
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                icon: const Icon(Icons.menu_rounded),
              ),
            ),
          ],
        ),
        drawer: Drawer(
          child: SafeArea(
            child: ListView(
              children: [
                for (final tab in tabs)
                  ListTile(
                    title: Text(tab.title),
                    onTap: () {
                      choose(tab);
                      Navigator.pop(context);
                    },
                  ),
              ],
            ),
          ),
        ),
        drawerEnableOpenDragGesture: !open,
        drawerEdgeDragWidth: selected.range == DrawerRange.full
            ? MediaQuery.sizeOf(context).width
            : QhControl.minTouch,
        body: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(QhSpacing.md),
              child: ListView(
                children: [
                  LayoutBuilder(
                    builder: (_, b) => QhSegmented(
                      labels: const ['更多模式', '横向滑动'],
                      width: b.maxWidth,
                      selectedIndex: mode.index,
                      onSelect: (i) =>
                          setState(() => mode = BottomMode.values[i]),
                    ),
                  ),
                  for (final tab in tabs)
                    ListTile(
                      leading: Icon(QhBottomBar.iconFor(tab)),
                      title: Text(tab.title),
                      selected: selected == tab,
                      onTap: () => choose(tab),
                      trailing: IconButton(
                        tooltip: '上移${tab.title}',
                        icon: const Icon(Icons.arrow_upward_rounded),
                        onPressed: tabs.first == tab
                            ? null
                            : () => setState(() {
                                final i = tabs.indexOf(tab);
                                tabs.insert(i - 1, tabs.removeAt(i));
                              }),
                      ),
                    ),
                ],
              ),
            ),
            if (open)
              Positioned.fill(
                child: MainMorePanel(
                  tabs: layout.extra,
                  active: selected,
                  dismiss: () => choose(selected),
                  edit: () => choose(selected),
                  choose: choose,
                ),
              ),
          ],
        ),
        bottomNavigationBar: QhBottomBar(
          tabs: tabs,
          selected: selected,
          mode: mode,
          expanded: open,
          onMore: () => setState(() => open = !open),
          onSelected: choose,
        ),
      ),
    );
  }
}
