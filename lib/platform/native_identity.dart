// Stable data-space id and writer generation persisted for native surfaces.
// Native commands carrying an older identity are rejected after a backup reset.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../app/app_preferences.dart';

class NativeIdentity {
  const NativeIdentity({
    required this.dataSpaceId,
    required this.writerGeneration,
  });

  final String dataSpaceId;
  final int writerGeneration;
}

class NativeIdentityController extends Notifier<NativeIdentity> {
  @override
  NativeIdentity build() {
    final preferences = ref.watch(sharedPreferencesProvider);
    var dataSpaceId = preferences.getString(_dataSpaceKey);
    if (dataSpaceId == null || dataSpaceId.isEmpty) {
      dataSpaceId = const Uuid().v4();
      preferences.setString(_dataSpaceKey, dataSpaceId);
    }
    var generation = preferences.getInt(_generationKey) ?? 1;
    if (generation < 1) {
      generation = 1;
      preferences.setInt(_generationKey, generation);
    }
    return NativeIdentity(
      dataSpaceId: dataSpaceId,
      writerGeneration: generation,
    );
  }

  void rotateForNewDataSpace() {
    final next = NativeIdentity(
      dataSpaceId: const Uuid().v4(),
      writerGeneration: state.writerGeneration + 1,
    );
    final preferences = ref.read(sharedPreferencesProvider);
    preferences.setString(_dataSpaceKey, next.dataSpaceId);
    preferences.setInt(_generationKey, next.writerGeneration);
    state = next;
  }
}

final nativeIdentityProvider =
    NotifierProvider<NativeIdentityController, NativeIdentity>(
      NativeIdentityController.new,
    );

const _dataSpaceKey = 'native.data_space_id';
const _generationKey = 'native.writer_generation';
