import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_models.dart';
import '../game/game_engine.dart';
import '../game/models.dart';

class OpenAiCompatibleClient {
  OpenAiCompatibleClient({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  Future<GameCommand> decide({
    required ApiProfile profile,
    required String apiKey,
    required AiDecisionRequest request,
    int? timeoutSecondsOverride,
  }) async {
    final uri = _endpoint(profile);
    final response = await _client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(
            buildRequestBody(profile: profile, request: request),
          ),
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

  Map<String, Object?> buildRequestBody({
    required ApiProfile profile,
    required AiDecisionRequest request,
  }) {
    final roleGoal = request.visibleContext.yourRole == '狼人'
        ? '你的目标是与狼人队友配合，通过发言、夜间行动和投票达成狼人胜利条件。'
        : '你的目标是依据公开发言和自己的合法私密信息找出狼人，避免把推测说成已知事实。';
    final correction = request.correction == null
        ? ''
        : '上次输出不合法：${request.correction}。请只修正 JSON，不要解释。\n';
    return {
      'model': profile.model,
      'temperature': profile.temperature,
      'messages': [
        {
          'role': 'system',
          'content':
              '你正在参加一局中文 12 人狼人杀，固定板子为 4 狼人、4 平民、预言家、女巫、猎人、守卫。'
              '你是 ${request.actorSeat} 号，身份是 ${request.visibleContext.yourRole}，性格：${request.actorPersonality}。'
              '$roleGoal 只能依据提供的可见信息决策，不得假设或声称知道隐藏身份。'
              '不要输出思维过程、Markdown 或额外字段，只输出一个 JSON 对象。',
        },
        {
          'role': 'user',
          'content':
              '$correction${_instruction(request.phase)}\n'
              '可见信息：${jsonEncode(request.visibleContext.toJson())}',
        },
      ],
    };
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
    try {
      final decoded = jsonDecode(cleaned.substring(start, end + 1));
      if (decoded is! Map) {
        throw const FormatException('AI 返回的 JSON 不是对象');
      }
      final json = Map<String, Object?>.from(decoded);
      final text = json['text'];
      final targetSeat = json['targetSeat'];
      final choice = json['choice'];
      if (text != null && text is! String) {
        throw const FormatException('text 必须是字符串');
      }
      if (targetSeat != null && targetSeat is! num) {
        throw const FormatException('targetSeat 必须是数字或 null');
      }
      if (choice != null && choice is! String) {
        throw const FormatException('choice 必须是字符串');
      }
      return GameCommand(
        text: text as String?,
        targetSeat: (targetSeat as num?)?.toInt(),
        choice: choice as String?,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('AI 返回的 JSON 结构不合法');
    }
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

  String _instruction(GamePhase phase) {
    return switch (phase) {
      GamePhase.nightGuard => '选择合法守护目标，也可空守。只输出 {"targetSeat":数字或null}。',
      GamePhase.nightWolf =>
        '参考 wolfTeamProposals 与狼队统一袭击目标，也可放弃。只输出 {"targetSeat":数字或null}。',
      GamePhase.nightWitch =>
        '决定使用解药、毒药或不用药；只有毒人时填写目标。只输出 {"choice":"heal|poison|pass","targetSeat":数字或null}。',
      GamePhase.nightSeer => '选择合法查验目标，也可放弃。只输出 {"targetSeat":数字或null}。',
      GamePhase.sheriffSignup =>
        '只决定是否报名上警，不要演说。只输出 {"choice":"candidate|skip"}。',
      GamePhase.sheriffCampaign => '作 30 到 100 个中文字符的竞选发言。只输出 {"text":"发言"}。',
      GamePhase.sheriffVote || GamePhase.dayVote =>
        '根据公开信息选择 legalTargets 中的投票目标，也可弃票。只输出 {"targetSeat":数字或null}。',
      GamePhase.dayDiscussion =>
        '用 30 到 100 个中文字符公开发言；区分公开事实与个人推测，不要复述规则。只输出 {"text":"发言"}。',
      GamePhase.speechOrderChoice =>
        '选择发言方向。只输出 {"choice":"clockwise|counterClockwise"}。',
      GamePhase.lastWords =>
        '给出简短遗言；只有可开枪猎人才填写合法目标。只输出 {"text":"遗言","targetSeat":数字或null}。',
      GamePhase.badgeTransfer =>
        '选择合法的警徽移交目标，或用 null 撕毁。只输出 {"targetSeat":数字或null}。',
      _ => '当前阶段不应请求 AI 行动。只输出 {}。',
    };
  }
}

class AiRequestException implements Exception {
  const AiRequestException(this.message);
  final String message;
  @override
  String toString() => message;
}
