import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../game/game_engine.dart';
import '../game/models.dart';

class OpenAiCompatibleClient {
  OpenAiCompatibleClient({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  Future<GameCommand> decide({
    required ApiProfile profile,
    required String apiKey,
    required PlayerState actor,
    required GameState state,
    required Map<String, Object?> visibleContext,
    int? timeoutSecondsOverride,
  }) async {
    final uri = _endpoint(profile);
    final instruction = _instruction(state, actor);
    final response = await _client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': profile.model,
            'temperature': profile.temperature,
            'messages': [
              {
                'role': 'system',
                'content':
                    '你正在参加一局中文狼人杀。你是 ${actor.seat} 号，性格：${actor.personality}。只依据提供的可见信息决策，不得假设隐藏身份。不要输出思维过程，只输出一个 JSON 对象。',
              },
              {
                'role': 'user',
                'content': '$instruction\n可见信息：${jsonEncode(visibleContext)}',
              },
            ],
          }),
        )
        .timeout(
          Duration(seconds: timeoutSecondsOverride ?? profile.timeoutSeconds),
        );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiRequestException('模型接口返回 ${response.statusCode}');
    }
    final body =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>;
    final choices = body['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw const AiRequestException('模型没有返回选择');
    }
    final message = Map<String, Object?>.from(
      (choices.first as Map)['message'] as Map,
    );
    final content = message['content'] as String? ?? '';
    return parseCommand(content);
  }

  Future<void> testConnection(ApiProfile profile, String apiKey) async {
    final response = await _client
        .post(
          _endpoint(profile),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': profile.model,
            'max_tokens': 8,
            'messages': const [
              {'role': 'user', 'content': 'Reply with OK.'},
            ],
          }),
        )
        .timeout(Duration(seconds: profile.timeoutSeconds));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiRequestException('连接失败：HTTP ${response.statusCode}');
    }
  }

  GameCommand parseCommand(String source) {
    final cleaned = source
        .replaceAll(RegExp(r'^```(?:json)?\s*|\s*```$', multiLine: true), '')
        .trim();
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const FormatException('AI 返回内容不是 JSON');
    }
    final json =
        jsonDecode(cleaned.substring(start, end + 1)) as Map<String, Object?>;
    return GameCommand(
      text: json['text'] as String?,
      targetSeat: (json['targetSeat'] as num?)?.toInt(),
      choice: json['choice'] as String?,
    );
  }

  Uri _endpoint(ApiProfile profile) {
    final base = profile.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse(
      base.endsWith('/chat/completions') ? base : '$base/chat/completions',
    );
    if (uri.scheme != 'https' &&
        !(profile.allowInsecureHttp && uri.scheme == 'http')) {
      throw const AiRequestException('默认只允许 HTTPS；局域网 HTTP 需显式开启');
    }
    return uri;
  }

  String _instruction(GameState state, PlayerState actor) {
    final schema =
        '{"text":"公开发言或遗言","targetSeat":数字或null,"choice":"candidate|skip|heal|poison|pass|clockwise|counterClockwise|explode"}';
    return switch (state.phase) {
      GamePhase.nightGuard => '选择合法守护目标，targetSeat 可为 null。输出 $schema',
      GamePhase.nightWolf => '与狼队目标一致地选择袭击目标。输出 $schema',
      GamePhase.nightWitch =>
        'choice 只能是 heal、poison 或 pass；使用毒药时给 targetSeat。输出 $schema',
      GamePhase.nightSeer => '选择一名合法玩家查验。输出 $schema',
      GamePhase.sheriffSignup =>
        '只决定是否报名上警，不要发表竞选演说；choice 为 candidate 或 skip。输出 $schema',
      GamePhase.sheriffCampaign => '你已报名上警，请作 30 到 100 个中文字符的竞选发言。输出 $schema',
      GamePhase.sheriffVote ||
      GamePhase.dayVote => '根据公开信息选择合法投票目标，也可弃票。输出 $schema',
      GamePhase.dayDiscussion =>
        '用 30 到 100 个中文字符公开发言，避免复述规则。此调用只负责发言，不要在这里自爆。输出 $schema',
      GamePhase.speechOrderChoice =>
        '你是警长，选择 clockwise 或 counterClockwise 决定发言方向。输出 $schema',
      GamePhase.postSpeechReaction =>
        '刚刚有一段公开发言结束。若你是存活狼人，可根据目前所有可见信息选择 choice=explode 自爆，否则 choice=pass。不要发表新发言。输出 $schema',
      GamePhase.lastWords => '给出简短遗言；若你是可开枪猎人，可选择合法 targetSeat。输出 $schema',
      GamePhase.badgeTransfer => '选择警徽移交目标，或 targetSeat=null 撕毁。输出 $schema',
      _ => '提交合法行动。输出 $schema',
    };
  }
}

class AiRequestException implements Exception {
  const AiRequestException(this.message);
  final String message;
  @override
  String toString() => message;
}
