// Strict v2 appearance codec with legacy `:root` variable migration.
// Validation is all-or-nothing: 64 KiB limit, duplicate-key detection, known
// keys and enums, complete scene orders and normalized accents. Writes emit
// only v2 rules and fall back to compact JSON when pretty text exceeds the cap.
import 'dart:convert';

import '../models/appearance.dart';

/// Maximum UTF-8 size accepted for imported or exported appearance rules.
const appearanceMaxBytes = 64 * 1024;

/// User-facing validation failure raised before any rules are applied.
class AppearanceFormatException implements Exception {
  const AppearanceFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads, validates and writes portable appearance rule documents.
class AppearanceCodec {
  AppearanceCodec(this.catalog);

  final AppearanceCatalog catalog;

  static final _accentPattern = RegExp(r'^#[0-9a-fA-F]{6}$');
  static final _legacyVariable = RegExp(r'^--qh-([a-z-]+)\s*:\s*(.+)$');
  static final _legacyPixels = RegExp(r'^([0-9]+)px$');
  static const _rootKeys = {
    'version',
    'preset',
    'brand',
    'mode',
    'style',
    'components',
    'layout',
    'pages',
  };
  static const _pageKeys = {'style', 'components', 'layout', 'orders'};
  static const _styleKeys = {'radius', 'rhythm', 'accent'};

  /// Parses [text], rejecting malformed, oversized or out-of-catalog rules.
  AppearanceConfig read(String text) {
    if (text.length > appearanceMaxBytes ||
        utf8.encode(text).length > appearanceMaxBytes) {
      throw const AppearanceFormatException('主题文本超过 64 KiB。');
    }
    final trimmed = text.startsWith('\uFEFF')
        ? text.substring(1).trim()
        : text.trim();
    if (trimmed.startsWith(':root')) return _readLegacy(trimmed);
    final root = _StrictJsonParser(trimmed).parse();
    final object = _object(root, _rootKeys, '主题');
    final version = object['version'];
    if (version is! num || version != 2) {
      throw const AppearanceFormatException('主题版本须为 2。');
    }
    final preset = object.containsKey('preset')
        ? _choice(object['preset'], catalog.presets.keys, '预设')!
        : catalog.defaultPreset;
    final modeName = object.containsKey('mode')
        ? _choice(
            object['mode'],
            AppearanceMode.values.map((item) => item.name),
            '显示模式',
          )
        : null;
    final brandName = object.containsKey('brand')
        ? _choice(
            object['brand'],
            AppearanceBrand.values.map((item) => item.name),
            '品牌',
          )
        : null;
    final pages = <String, AppearanceLayer>{};
    if (object.containsKey('pages')) {
      final pageMap = _object(
        object['pages'],
        catalog.pages.keys.toSet(),
        '页面',
      );
      for (final entry in pageMap.entries) {
        final rules = _object(entry.value, _pageKeys, '页面规则');
        final layer = _readLayer(rules);
        pages[entry.key] = AppearanceLayer(
          style: layer.style,
          components: layer.components,
          layout: layer.layout,
          orders: _readOrders(entry.key, rules),
        );
      }
    }
    return AppearanceConfig(
      preset: preset,
      mode: modeName == null
          ? null
          : AppearanceMode.values.firstWhere((item) => item.name == modeName),
      brand: brandName == null
          ? null
          : AppearanceBrand.values.firstWhere((item) => item.name == brandName),
      global: _readLayer(object),
      pages: pages,
    );
  }

  /// Serializes [config] as pretty v2 JSON, falling back to compact JSON.
  String write(AppearanceConfig config) {
    final root = <String, Object?>{
      'version': 2,
      'preset': config.preset,
      if (config.mode != null) 'mode': config.mode!.name,
      if (config.brand != null) 'brand': config.brand!.name,
    };
    _writeLayer(root, config.global);
    if (config.pages.isNotEmpty) {
      root['pages'] = {
        for (final entry in config.pages.entries)
          entry.key: _writeLayerValue(entry.value),
      };
    }
    final pretty = const JsonEncoder.withIndent('  ').convert(root);
    if (utf8.encode(pretty).length <= appearanceMaxBytes) return pretty;
    final compact = jsonEncode(root);
    if (utf8.encode(compact).length > appearanceMaxBytes) {
      throw const AppearanceFormatException('主题文本超过 64 KiB。');
    }
    return compact;
  }

  AppearanceLayer _readLayer(Map<String, dynamic> object) {
    final style = object.containsKey('style')
        ? _readStyle(object['style'])
        : const AppearanceStyle();
    final components = <String, AppearanceStyle>{};
    if (object.containsKey('components')) {
      final map = _object(
        object['components'],
        catalog.roles.keys.toSet(),
        '控件类型',
      );
      for (final entry in map.entries) {
        components[entry.key] = _readStyle(entry.value);
      }
    }
    final layout = <String, String>{};
    if (object.containsKey('layout')) {
      final map = _object(
        object['layout'],
        catalog.layouts.keys.toSet(),
        '页面排布',
      );
      for (final entry in map.entries) {
        final definition = catalog.layouts[entry.key]!;
        layout[entry.key] = _choice(
          entry.value,
          definition.choices.keys,
          '排布 ${entry.key}',
        )!;
      }
    }
    return AppearanceLayer(
      style: style,
      components: components,
      layout: layout,
    );
  }

  AppearanceStyle _readStyle(Object? value) {
    final object = _object(value, _styleKeys, '控件样式');
    int? radius;
    if (object.containsKey('radius')) {
      final rawRadius = object['radius'];
      if (rawRadius is! num ||
          rawRadius != rawRadius.truncate() ||
          rawRadius < 0 ||
          rawRadius > 32) {
        throw const AppearanceFormatException('圆角须为 0 至 32 的整数。');
      }
      radius = rawRadius.toInt();
    }
    final rhythmName = object.containsKey('rhythm')
        ? _choice(
            object['rhythm'],
            AppearanceRhythm.values.map((item) => item.id),
            '间距',
          )
        : null;
    String? accent;
    if (object.containsKey('accent')) {
      accent = _normalizeAccent(_string(object['accent'], '强调色'));
    }
    return AppearanceStyle(
      radius: radius,
      rhythm: rhythmName == null
          ? null
          : AppearanceRhythm.values.firstWhere((item) => item.id == rhythmName),
      accent: accent,
    );
  }

  Map<String, List<String>> _readOrders(
    String page,
    Map<String, dynamic> rules,
  ) {
    if (!rules.containsKey('orders')) return const {};
    final available = {
      for (final entry in catalog.scenes.entries)
        if (entry.value.page == page) entry.key: entry.value,
    };
    final object = _object(rules['orders'], available.keys.toSet(), '页面区块');
    final result = <String, List<String>>{};
    for (final entry in object.entries) {
      final order = entry.value;
      final slots = available[entry.key]!.slots.keys.toSet();
      if (order is! List || order.length != slots.length) {
        throw const AppearanceFormatException('区块顺序须包含该场景的每个区块一次。');
      }
      final values = <String>[];
      for (final item in order) {
        if (item is! String) {
          throw const AppearanceFormatException('区块顺序须包含该场景的每个区块一次。');
        }
        values.add(item);
      }
      if (values.toSet().length != values.length ||
          values.toSet().difference(slots).isNotEmpty) {
        throw const AppearanceFormatException('区块顺序须包含该场景的每个区块一次。');
      }
      result[entry.key] = values;
    }
    return result;
  }

  AppearanceConfig _readLegacy(String text) {
    final opening = text.indexOf('{');
    if (opening < 0 ||
        text.substring(0, opening).trimRight() != ':root' ||
        !text.endsWith('}')) {
      throw const AppearanceFormatException('请填写 v2 JSON 或 v1 的 :root 变量。');
    }
    final declarations = text.substring(opening + 1, text.length - 1);
    if (declarations.contains('{') || declarations.contains('}')) {
      throw const AppearanceFormatException('v1 样式项无效。');
    }
    var layer = const AppearanceLayer();
    final seen = <String>{};
    for (final declaration
        in declarations
            .split(';')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)) {
      final match = _legacyVariable.firstMatch(declaration);
      if (match == null) {
        throw const AppearanceFormatException('v1 样式项无效。');
      }
      final key = match.group(1)!;
      final value = match.group(2)!.trim();
      if (!seen.add(key)) {
        throw const AppearanceFormatException('v1 样式项重复。');
      }
      switch (key) {
        case 'accent':
          final accent = _normalizeAccent(value);
          layer = layer.editStyle(
            null,
            (style) => style.copyWith(accent: accent),
          );
        case 'row-density':
          final rhythm = switch (value) {
            'comfortable' => AppearanceRhythm.regular,
            'compact' => AppearanceRhythm.compact,
            _ => throw const AppearanceFormatException('v1 行密度无效。'),
          };
          layer = layer.editStyle(
            null,
            (style) => style.copyWith(rhythm: rhythm),
          );
        case 'list-divider':
          if (!catalog.layouts['divider']!.choices.containsKey(value)) {
            throw const AppearanceFormatException('v1 行分隔无效。');
          }
          layer = layer.copyWith(layout: {...layer.layout, 'divider': value});
        case 'card-radius':
        case 'button-radius':
        case 'sheet-radius':
          final radius = _legacyPixels.firstMatch(value)?.group(1);
          final parsed = radius == null ? null : int.tryParse(radius);
          if (parsed == null || parsed < 0 || parsed > 32) {
            throw const AppearanceFormatException('v1 圆角须为 0 至 32px。');
          }
          final role = key.substring(0, key.indexOf('-'));
          layer = layer.editStyle(
            role,
            (style) => style.copyWith(radius: parsed),
          );
        default:
          throw const AppearanceFormatException('存在未登记的 v1 样式。');
      }
    }
    return AppearanceConfig(preset: catalog.defaultPreset, global: layer);
  }

  void _writeLayer(Map<String, Object?> target, AppearanceLayer layer) {
    final value = _writeLayerValue(layer);
    target.addAll(value);
  }

  Map<String, Object?> _writeLayerValue(AppearanceLayer layer) {
    return {
      if (!layer.style.isEmpty) 'style': _styleToJson(layer.style),
      if (layer.components.isNotEmpty)
        'components': {
          for (final entry in layer.components.entries)
            entry.key: _styleToJson(entry.value),
        },
      if (layer.layout.isNotEmpty) 'layout': layer.layout,
      if (layer.orders.isNotEmpty) 'orders': layer.orders,
    };
  }

  Map<String, Object?> _styleToJson(AppearanceStyle style) {
    return {
      if (style.radius != null) 'radius': style.radius,
      if (style.rhythm != null) 'rhythm': style.rhythm!.id,
      if (style.accent != null) 'accent': style.accent,
    };
  }

  static String _normalizeAccent(String value) {
    if (!_accentPattern.hasMatch(value)) {
      throw const AppearanceFormatException('强调色须为六位色值，例如 #4D6EF5。');
    }
    return value.toUpperCase();
  }
}

Map<String, dynamic> _object(Object? value, Set<String> keys, String label) {
  if (value is! Map) {
    throw AppearanceFormatException('$label须为对象。');
  }
  final result = <String, dynamic>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String || !keys.contains(key)) {
      throw AppearanceFormatException('$label包含未登记的键。');
    }
    result[key] = entry.value;
  }
  return result;
}

String _string(Object? value, String label) {
  if (value is! String) {
    throw AppearanceFormatException('$label须为文本。');
  }
  return value;
}

String? _choice(Object? value, Iterable<String> allowed, String label) {
  final text = _string(value, label);
  if (!allowed.contains(text)) {
    throw AppearanceFormatException('$label的值无效。');
  }
  return text;
}

class _StrictJsonParser {
  _StrictJsonParser(this.text);

  static const _syntaxError = 'JSON 格式有误，请检查引号、括号和逗号。';
  static const _duplicateKey = '主题规则包含重复键。';
  static const _depthError = '主题规则嵌套过深。';
  static final _numberPattern = RegExp(
    r'^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$',
  );

  final String text;
  int index = 0;

  dynamic parse() {
    _skipWhitespace();
    final value = _value(0);
    _skipWhitespace();
    if (index != text.length) _syntax();
    return value;
  }

  dynamic _value(int depth) {
    if (depth > 12) {
      throw const AppearanceFormatException(_depthError);
    }
    _skipWhitespace();
    if (index >= text.length) _syntax();
    final char = text[index];
    if (char == '{') return _object(depth);
    if (char == '[') return _array(depth);
    if (char == '"') return _string();
    if (char == 't' && text.startsWith('true', index)) {
      index += 4;
      return true;
    }
    if (char == 'f' && text.startsWith('false', index)) {
      index += 5;
      return false;
    }
    if (char == 'n' && text.startsWith('null', index)) {
      index += 4;
      return null;
    }
    if (char == '-' || (char.codeUnitAt(0) >= 48 && char.codeUnitAt(0) <= 57)) {
      return _number();
    }
    _syntax();
  }

  Map<String, dynamic> _object(int depth) {
    index++;
    final result = <String, dynamic>{};
    _skipWhitespace();
    if (_consume('}')) return result;
    while (true) {
      _skipWhitespace();
      if (index >= text.length || text[index] != '"') _syntax();
      final key = _string();
      if (result.containsKey(key)) {
        throw const AppearanceFormatException(_duplicateKey);
      }
      _skipWhitespace();
      if (!_consume(':')) _syntax();
      result[key] = _value(depth + 1);
      _skipWhitespace();
      if (_consume('}')) return result;
      if (!_consume(',')) _syntax();
    }
  }

  List<dynamic> _array(int depth) {
    index++;
    final result = <dynamic>[];
    _skipWhitespace();
    if (_consume(']')) return result;
    while (true) {
      result.add(_value(depth + 1));
      _skipWhitespace();
      if (_consume(']')) return result;
      if (!_consume(',')) _syntax();
    }
  }

  String _string() {
    final start = index;
    index++;
    while (index < text.length) {
      final unit = text.codeUnitAt(index);
      if (unit < 0x20) _syntax();
      if (unit == 0x22) {
        index++;
        try {
          final value = jsonDecode(text.substring(start, index));
          if (value is! String) _syntax();
          return value;
        } on FormatException {
          _syntax();
        }
      }
      if (unit == 0x5c) {
        index++;
        if (index >= text.length) _syntax();
      }
      index++;
    }
    _syntax();
  }

  num _number() {
    final start = index;
    while (index < text.length && '0123456789+-.eE'.contains(text[index])) {
      index++;
    }
    final raw = text.substring(start, index);
    if (!_numberPattern.hasMatch(raw)) _syntax();
    if (raw.contains('.') || raw.contains('e') || raw.contains('E')) {
      final parsed = double.tryParse(raw);
      if (parsed == null || !parsed.isFinite) _syntax();
      return parsed;
    }
    final parsed = int.tryParse(raw);
    if (parsed == null) _syntax();
    return parsed;
  }

  bool _consume(String token) {
    if (text.startsWith(token, index)) {
      index += token.length;
      return true;
    }
    return false;
  }

  void _skipWhitespace() {
    while (index < text.length) {
      final unit = text.codeUnitAt(index);
      if (unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D) {
        index++;
      } else {
        break;
      }
    }
  }

  Never _syntax() {
    throw const AppearanceFormatException(_syntaxError);
  }
}
