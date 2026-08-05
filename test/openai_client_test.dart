import 'dart:convert';

import 'package:ai_boardroom/ai/ai_models.dart';
import 'package:ai_boardroom/ai/openai_client.dart';
import 'package:ai_boardroom/game/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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

  test('rejects incorrect JSON field types as a format error', () {
    expect(
      () => OpenAiCompatibleClient().parseCommand(
        '{"targetSeat":"7","choice":false}',
      ),
      throwsFormatException,
    );
  });

  test('uses a minimal phase-specific schema without explosion', () {
    final client = OpenAiCompatibleClient();
    final body = client.buildRequestBody(
      profile: _profile,
      request: _request(GamePhase.dayDiscussion),
    );
    final messages = body['messages']! as List;
    final userMessage = (messages.last as Map)['content']! as String;

    expect(userMessage, contains('只输出 {"text":"发言"}'));
    expect(userMessage, isNot(contains('explode')));
    expect(userMessage, isNot(contains('heal|poison')));
  });

  test(
    'actual HTTP body contains only the sanitized decision request',
    () async {
      Map<String, Object?>? capturedBody;
      final transport = MockClient((request) async {
        capturedBody = Map<String, Object?>.from(
          jsonDecode(request.body) as Map,
        );
        expect(request.headers['Authorization'], 'Bearer test-key');
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{"targetSeat":null}'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final client = OpenAiCompatibleClient(client: transport);
      final request = _request(
        GamePhase.dayVote,
        history: const [
          {'day': 1, 'seat': 2, 'kind': 'speech', 'text': '公开发言'},
          {'day': 1, 'seat': null, 'kind': 'private', 'text': '仅自己的查验结果'},
        ],
      );

      await client.decide(
        profile: _profile,
        apiKey: 'test-key',
        request: request,
      );

      final encoded = jsonEncode(capturedBody);
      expect(encoded, contains('仅自己的查验结果'));
      for (final hidden in const [
        'players',
        'guardTarget',
        'wolfTarget',
        'savedTarget',
        'poisonTarget',
        'seerTarget',
        'voteMap',
        'pendingDeaths',
        '另一个人的秘密',
      ]) {
        expect(encoded, isNot(contains(hidden)));
      }
    },
  );

  test('repair request includes only a concise validation error', () {
    final client = OpenAiCompatibleClient();
    final body = client.buildRequestBody(
      profile: _profile,
      request: _request(
        GamePhase.dayVote,
      ).withCorrection('targetSeat=99 不在 legalTargets 中'),
    );
    final messages = body['messages']! as List;
    final userMessage = (messages.last as Map)['content']! as String;

    expect(userMessage, contains('上次输出不合法'));
    expect(userMessage, contains('targetSeat=99 不在 legalTargets 中'));
    expect(userMessage, isNot(contains('explode')));
  });
}

const _profile = ApiProfile(
  id: 'test',
  name: '测试模型',
  baseUrl: 'https://example.com/v1',
  model: 'dsv4-flash',
);

AiDecisionRequest _request(
  GamePhase phase, {
  List<Map<String, Object?>> history = const [],
}) => AiDecisionRequest(
  actorSeat: 6,
  actorPersonality: '谨慎分析',
  phase: phase,
  visibleContext: AiVisibleContext(
    yourSeat: 6,
    yourRole: '平民',
    phase: phase,
    day: 1,
    night: 1,
    aliveSeats: const [1, 2, 3, 4, 5, 6],
    deadSeats: const [],
    sheriffSeat: 2,
    history: history,
    legalTargets: const [1, 2, 3, 4, 5],
  ),
);
