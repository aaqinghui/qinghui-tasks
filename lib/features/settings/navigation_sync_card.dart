// Destination-specific consent and conflict resolution for main navigation.
// Display the complete order, including tabs in More. Choices are applied
// only to the same data space and grant that produced the comparison.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';
import '../../app/app_preferences.dart';
import '../../application/habit_controller.dart';
import '../../application/s3_controller.dart';
import '../../application/sync_controller.dart';
import '../../domain/models/main_navigation.dart';

/// Shares the existing sync settings and manual transfer actions.
class NavigationSyncCard extends ConsumerWidget {
  const NavigationSyncCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = ref.watch(syncDestinationProvider);
    final repo = ref.watch(navigationRepositoryProvider);
    ref.watch(habitRevisionProvider);
    ref.watch(appPreferencesProvider.select((p) => (p.mainTabs, p.bottomMode)));
    if (repo == null ||
        target.phase != 'active' ||
        target.lease.source.isEmpty) {
      return const SizedBox.shrink();
    }
    final ticket = target.lease;
    final enabled = repo.authorized;
    final grant = repo.book.get(repo.target, 'navigation:grant');
    final current = repo.current!;
    final options = enabled ? repo.candidates : <NavigationLayout>[];
    final pos = enabled
        ? int.tryParse(repo.book.get(repo.space, 'legacyCandidate') ?? '')
        : null;
    String summary(NavigationLayout v) =>
        '${v.mode == BottomMode.more ? "更多模式" : "横向滑动"} · ${v.tabs.map((t) => t.title).join("、")}';
    Future<void> commit(void Function() change, {bool sync = true}) async {
      if (!context.mounted) return;
      try {
        repo.book.guard(ticket);
        if (grant != repo.book.get(repo.target, 'navigation:grant')) {
          throw StateError('授权已变化');
        }
        change();
        ref.read(appPreferencesProvider.notifier).refreshNavigation();
        ref.read(habitRevisionProvider.notifier).refresh();
      } on Object {
        showQhMessage(ScaffoldMessenger.of(context), '主导航设置已变化，请重新核对');
        return;
      }
      if (!sync) return;
      switch (ticket.channel) {
        case 'http':
          await ref.read(syncControllerProvider.notifier).syncNow();
        case 'webdav':
          await ref.read(webDavControllerProvider.notifier).sync();
        case 's3':
          await ref.read(s3ControllerProvider.notifier).sync();
      }
    }

    return Card(
      semanticContainer: false,
      child: Column(
        children: [
          SwitchListTile(
            title: const Text('主导航'),
            subtitle: Text(summary(current)),
            value: enabled,
            onChanged: (yes) async {
              if (yes) {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('开启主导航同步？'),
                    content: Text(
                      '与当前${switch (ticket.channel) {
                        "s3" => " S3 存储",
                        "webdav" => " WebDAV 目录",
                        _ => "清辉服务器",
                      }}双向同步底栏显示方式、页面和顺序。不同的设置可核对后选择。',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('开启'),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
              }
              await commit(() => repo.authorize(yes), sync: yes);
            },
          ),
          if (options.isNotEmpty) ...[
            const ListTile(title: Text('选择要保留的主导航')),
            for (final value in options)
              ListTile(
                title: Text(summary(value)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => commit(() {
                  if (!repo.candidates.any(
                    (c) => summary(c) == summary(value),
                  )) {
                    throw StateError('已改变');
                  }
                  repo.choose(value);
                }),
              ),
          ] else if (pos != null) ...[
            ListTile(
              title: const Text('习惯位置与主导航不同'),
              subtitle: Text('旧版设置 · ${summary(current.withPosition(pos))}'),
            ),
            OverflowBar(
              children: [
                TextButton(
                  onPressed: () => commit(
                    () => repo.book.put(repo.space, 'legacyCandidate', null),
                    sync: false,
                  ),
                  child: const Text('保留主导航'),
                ),
                TextButton(
                  onPressed: () => commit(() {
                    if (repo.book.get(repo.space, 'legacyCandidate') !=
                        '$pos') {
                      throw StateError('已改变');
                    }
                    repo.save(current.withPosition(pos), expected: current);
                    repo.book.put(repo.space, 'legacyCandidate', null);
                  }),
                  child: const Text('采用旧位置'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
