import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/agent_prompt_models.dart';

void main() {
  test('prompt names allow 200 user-visible characters', () {
    expect(AgentPromptRules.labelMaxLength, 200);
    expect(
      AgentPromptRules.validate(List.filled(200, '提').join(), '内容'),
      isNull,
    );
    expect(
      AgentPromptRules.validate(List.filled(201, '提').join(), '内容'),
      contains('200'),
    );
  });

  test('prompt name counting matches grapheme clusters used by TextField', () {
    final emoji200 = List.filled(200, '😀').join();
    final emoji201 = List.filled(201, '😀').join();
    final combined200 = List.filled(200, 'e\u0301').join();
    final combined201 = List.filled(201, 'e\u0301').join();

    expect(AgentPromptRules.validate(emoji200, '内容'), isNull);
    expect(AgentPromptRules.validate(emoji201, '内容'), contains('200'));
    expect(AgentPromptRules.validate(combined200, '内容'), isNull);
    expect(AgentPromptRules.validate(combined201, '内容'), contains('200'));
  });
}
