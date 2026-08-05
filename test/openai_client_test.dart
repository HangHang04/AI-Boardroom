import 'package:ai_boardroom/ai/openai_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses JSON wrapped in a markdown fence', () {
    final command = OpenAiCompatibleClient().parseCommand('''
```json
{"text":"我怀疑 7 号。","targetSeat":7,"choice":"pass"}
```
''');

    expect(command.text, '我怀疑 7 号。');
    expect(command.targetSeat, 7);
    expect(command.choice, 'pass');
  });

  test('rejects non-JSON model output', () {
    expect(
      () => OpenAiCompatibleClient().parseCommand('我选择 7 号'),
      throwsFormatException,
    );
  });
}
