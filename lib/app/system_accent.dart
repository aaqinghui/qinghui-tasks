import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/qh_theme.dart';

final systemAccentColorValueProvider = Provider<int?>((ref) => null);
final systemDynamicSchemeValueProvider = Provider<QhPlatformColorScheme?>(
  (ref) => null,
);

class SystemAccentRefreshController extends Notifier<int?> {
  @override
  int? build() => null;

  void setValue(int? value) {
    if (state != value) state = value;
  }
}

final systemAccentRefreshedProvider =
    NotifierProvider<SystemAccentRefreshController, int?>(
      SystemAccentRefreshController.new,
    );

class SystemDynamicSchemeRefreshController
    extends Notifier<QhPlatformColorScheme?> {
  @override
  QhPlatformColorScheme? build() => null;

  void setValue(QhPlatformColorScheme? value) {
    if (state != value) state = value;
  }
}

final systemDynamicSchemeRefreshedProvider =
    NotifierProvider<
      SystemDynamicSchemeRefreshController,
      QhPlatformColorScheme?
    >(SystemDynamicSchemeRefreshController.new);
