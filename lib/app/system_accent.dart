import 'package:flutter_riverpod/flutter_riverpod.dart';

final systemAccentColorValueProvider = Provider<int?>((ref) => null);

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
