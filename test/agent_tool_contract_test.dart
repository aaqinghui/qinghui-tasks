import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/agent_tool_gate.dart';
import 'package:qinghui_tasks/domain/models/agent.dart';

void main() {
  test('runtime bundle and host catalog expose the same 24 tools', () {
    final bundle = _bundleJavaScript();
    final source = File('tools/agent-runtime/src/main.mjs').readAsStringSync();
    final start = source.indexOf('const QINGHUI_TOOLS = [');
    final end = source.indexOf('const QINGHUI_TOOL_NAMES', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final declarations = source.substring(start, end);
    final runtimeNames = {
      'current_time',
      ...RegExp(
        r'nativeTool\("([a-z_]+)"',
      ).allMatches(declarations).map((match) => match.group(1)!),
    };
    final triggerMatch = RegExp(
      r'const SYNC_TRIGGER_TOOLS = \[([\s\S]*?)\];',
    ).firstMatch(source)!.group(1)!;
    final runtimeWrites = RegExp(
      r'"([a-z_]+)"',
    ).allMatches(triggerMatch).map((match) => match.group(1)!).toSet();

    expect(runtimeNames, hasLength(24));
    expect(runtimeNames, AgentToolCatalog.names.toSet());
    expect(runtimeWrites, hasLength(20));
    expect(runtimeWrites, AgentToolCatalog.writeNames.toSet());
    for (final name in runtimeNames) {
      expect(bundle, contains('"$name"'), reason: 'bundle contains $name');
    }
    expect(AgentToolCatalog.tools, hasLength(24));
    expect(AgentToolCatalog.names, hasLength(24));
    expect(AgentToolCatalog.writeNames, hasLength(20));
    expect(
      AgentToolCatalog.tools.map((tool) => tool.name).toSet(),
      AgentToolCatalog.names,
    );
    expect(
      AgentToolCatalog.tools
          .where((tool) => tool.write)
          .map((tool) => tool.name)
          .toSet(),
      AgentToolCatalog.writeNames,
    );
    for (final tool in AgentToolCatalog.tools) {
      expect(tool.label.trim(), isNotEmpty, reason: '${tool.name} label');
      expect(
        tool.description.trim(),
        isNotEmpty,
        reason: '${tool.name} description',
      );
    }
  });

  test('every catalog tool is gated according to its read/write contract', () {
    final gate = AgentToolGate();
    for (final tool in AgentToolCatalog.tools) {
      final result = gate.call(
        enabledTools: AgentToolCatalog.names,
        name: tool.name,
        arguments: const {},
        operationId: 'contract-${tool.name}',
        invoke: () => {'invoked': tool.name},
      );
      if (tool.write) {
        expect(
          result['code'],
          'APPROVAL_REQUIRED',
          reason: '${tool.name} must require approval',
        );
      } else {
        expect(result['ok'], isTrue, reason: '${tool.name} is read-only');
        expect((result['data'] as Map)['invoked'], tool.name);
      }
    }
  });
}

String _bundleJavaScript() {
  final html = File('assets/agent/index.html').readAsStringSync();
  final match = RegExp(
    r'<script id="qh-bundle" type="application/json">(.*?)</script>',
    dotAll: true,
  ).firstMatch(html);
  expect(match, isNotNull, reason: 'embedded agent bundle script is missing');
  return jsonDecode(match!.group(1)!) as String;
}
