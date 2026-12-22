import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/qh_appearance.dart';
import 'package:qinghui_tasks/domain/models/appearance.dart';
import 'package:qinghui_tasks/domain/services/appearance_codec.dart';

Map<String, Object?> _styleMap(AppearanceStyle style) {
  return {
    if (style.radius != null) 'radius': style.radius,
    if (style.rhythm != null) 'rhythm': style.rhythm!.id,
    if (style.accent != null) 'accent': style.accent,
  };
}

void main() {
  final catalog = qhAppearanceCatalog;
  final codec = AppearanceCodec(catalog);
  final layoutSource = File('design/layout-v2.json').readAsStringSync();
  final fixtures =
      jsonDecode(File('design/parity/layout-v2-cases.json').readAsStringSync())
          as Map<String, dynamic>;

  test('catalog exposes the shared v2 declaration counts', () {
    expect(catalog.roles, hasLength(28));
    expect(catalog.pages, hasLength(25));
    expect(catalog.scenes, hasLength(39));
    expect(catalog.layouts, hasLength(13));
    expect(catalog.defaultPreset, 'calm');
    expect(
      catalog.scenes.values.every(
        (scene) => catalog.pages.containsKey(scene.page),
      ),
      isTrue,
    );
  });

  test('shared v2 themes resolve style, layout and scene order', () {
    final themes = fixtures['themes'] as Map<String, dynamic>;
    final cases = fixtures['resolve'] as List<dynamic>;
    for (final raw in cases) {
      final testCase = raw as Map<String, dynamic>;
      final themeName = testCase['theme'] as String;
      final config = codec.read(jsonEncode(themes[themeName]));
      final sceneName = testCase['scene'] as String;
      final scene = catalog.scenes[sceneName]!;
      final role = testCase['role'] as String?;
      final style = catalog.resolveStyle(config, page: scene.page, role: role);
      expect(
        codec.read(codec.write(config)),
        config,
        reason: 'round trip $themeName',
      );
      if (testCase.containsKey('style')) {
        final actual = _styleMap(style);
        final expected = testCase['style'] as Map<String, dynamic>;
        for (final attribute in expected.entries) {
          expect(
            actual[attribute.key],
            attribute.value,
            reason: '${attribute.key} for $themeName/$sceneName/$role',
          );
        }
      }
      if (testCase['layout'] is Map) {
        final layout = catalog.resolveLayout(config, page: scene.page);
        for (final entry
            in (testCase['layout'] as Map<String, dynamic>).entries) {
          expect(
            layout[entry.key],
            entry.value,
            reason: 'layout ${entry.key} for $themeName/$sceneName',
          );
        }
      }
      if (testCase['order'] is List) {
        expect(
          catalog.order(config, sceneName),
          testCase['order'],
          reason: 'order for $themeName/$sceneName',
        );
      }
    }
    expect(codec.read(jsonEncode(themes['mixed'])).mode, AppearanceMode.system);
  });

  test('invalid v2 documents are rejected before changing any rule', () {
    final active = codec.read(
      jsonEncode((fixtures['themes'] as Map<String, dynamic>)['mixed']),
    );
    for (final raw in fixtures['rejectAndKeepActive'] as List<dynamic>) {
      expect(
        () => codec.read(jsonEncode(raw)),
        throwsA(isA<AppearanceFormatException>()),
        reason: jsonEncode(raw),
      );
      expect(active.preset, 'compact');
      expect(catalog.layoutValue(active, 'actions', page: 'editor'), 'bottom');
    }
  });

  test('rejects malformed duplicate unknown wrong-type and oversized text', () {
    final invalidTexts = [
      '{"version":2,}',
      "{'version':2}",
      '{/* Comment */"version":2}',
      '{"version":2,"version":2}',
      '{"version":2,"style":{"radius":1,"radius":2}}',
      '{"version":2,"brand":null}',
      '{"version":"2"}',
      '{"version":2,"style":{"radius":8.1}}',
      '{"version":2,"style":{"radius":1e2000000000}}',
      '{"version":2,"layout":{"quick":true}}',
      '{"version":2,"components":{"notRegistered":{}}}',
      '{"version":2,"pages":{"editor":{"orders":{"editor":["checklist","schedule"]}}}}',
      '{"version":2}{"version":2}',
      '<script>window.alert(1)</script>',
      ':root { --qh-accent: url(abc); }',
      ':root { --qh-card-radius: 1px; --qh-card-radius: 4px; }',
      '{"version":2}${' ' * appearanceMaxBytes}',
      '中' * (appearanceMaxBytes ~/ 3 + 1),
    ];
    for (final text in invalidTexts) {
      expect(
        () => codec.read(text),
        throwsA(isA<AppearanceFormatException>()),
        reason: text.length > 200 ? text.substring(0, 80) : text,
      );
    }
    expect(
      () => codec.read('{"version":2,"version":2}'),
      throwsA(
        isA<AppearanceFormatException>().having(
          (error) => error.message,
          'message',
          contains('重复键'),
        ),
      ),
    );
    expect(
      () => codec.read(' ' * (appearanceMaxBytes + 1)),
      throwsA(
        isA<AppearanceFormatException>().having(
          (error) => error.message,
          'message',
          contains('64 KiB'),
        ),
      ),
    );
  });

  test('legacy root variables migrate to equivalent v2 rules', () {
    final legacy = fixtures['legacy'] as Map<String, dynamic>;
    final config = codec.read(legacy['input'] as String);
    final expected = legacy['expected'] as Map<String, dynamic>;
    final roundTrip = codec.write(config);
    final encoded = jsonDecode(roundTrip) as Map<String, dynamic>;
    for (final entry in expected.entries) {
      expect(encoded[entry.key], entry.value);
    }
    expect(codec.read(roundTrip), config);
  });

  test('write omits absent display overrides and keeps explicit ones', () {
    const minimal = AppearanceConfig(preset: 'calm');
    final minimalText = codec.write(minimal);
    expect(minimalText, isNot(contains('"mode"')));
    expect(minimalText, isNot(contains('"brand"')));
    final imported = codec.read(
      jsonEncode({
        'version': 2,
        'preset': 'compact',
        'mode': 'dark',
        'brand': 'ocean',
      }),
    );
    expect(imported.mode, AppearanceMode.dark);
    expect(imported.brand, AppearanceBrand.ocean);
    final exported = codec.write(imported);
    expect(jsonDecode(exported)['mode'], 'dark');
    expect(jsonDecode(exported)['brand'], 'ocean');
  });

  test(
    'defaults, example and appearance tokens resolve from design assets',
    () {
      final defaults = codec.read('{"version":2}');
      expect(defaults.preset, catalog.defaultPreset);
      for (final entry in catalog.layouts.entries) {
        expect(
          catalog.layoutValue(defaults, entry.key),
          catalog.presetLayout(catalog.defaultPreset)[entry.key],
        );
      }
      final example =
          (jsonDecode(layoutSource) as Map<String, dynamic>)['example'] as Map;
      final exampleConfig = codec.read(jsonEncode(example));
      expect(
        catalog
            .resolveStyle(exampleConfig, page: 'editor', role: 'button')
            .radius,
        20,
      );
      expect(
        catalog.radiusFor(
          const AppearanceConfig(preset: 'calm'),
          role: 'button',
        ),
        12,
      );
      expect(
        catalog.radiusFor(
          const AppearanceConfig(preset: 'compact'),
          role: 'button',
        ),
        8,
      );
      expect(catalog.gapFor(const AppearanceConfig(preset: 'compact')), 6);
      final mixed = codec.read(
        jsonEncode((fixtures['themes'] as Map<String, dynamic>)['mixed']),
      );
      final reset = mixed.editLayer(
        'editor',
        (layer) =>
            layer.editStyle('button', (style) => style.copyWith(radius: null)),
      );
      expect(
        catalog.resolveStyle(reset, page: 'editor', role: 'button').radius,
        12,
      );
      expect(catalog.order(reset, 'editor'), ['tags', 'schedule', 'checklist']);
      final calm = reset.copyWith(preset: 'calm');
      expect(catalog.layoutValue(calm, 'actions', page: 'editor'), 'bottom');
      expect(catalog.order(calm, 'editor'), ['tags', 'schedule', 'checklist']);
    },
  );
}
