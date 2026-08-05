import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'ai/openai_client.dart';
import 'data/app_repository.dart';
import 'game/game_engine.dart';
import 'game/models.dart';
import 'game/projections.dart';

typedef AutomationDelay = Future<void> Function(Duration duration);

class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController({
    AppRepository? repository,
    GameEngine? engine,
    OpenAiCompatibleClient? aiClient,
    AutomationDelay? delay,
  }) : repository = repository ?? AppRepository(),
       engine = engine ?? GameEngine(),
       aiClient = aiClient ?? OpenAiCompatibleClient(),
       _delay = delay ?? Future<void>.delayed {
    WidgetsBinding.instance.addObserver(this);
  }

  final AppRepository repository;
  final GameEngine engine;
  final OpenAiCompatibleClient aiClient;
  final AutomationDelay _delay;
  final Random _random = Random();

  List<ApiProfile> profiles = [];
  List<GameState> games = [];
  GameState? currentGame;
  bool loading = true;
  bool busy = false;
  bool automationRunning = false;
  String automationStatus = '等待开始';
  String? error;
  String? automationFailure;

  PlayerState? _failedActor;
  int _runToken = 0;
  bool _screenActive = false;
  bool _foreground = true;

  PlayerState? get currentActor =>
      currentGame == null ? null : engine.currentActor(currentGame!);

  HumanGameView? get humanView {
    final game = currentGame;
    if (game == null) return null;
    final actor = engine.currentActor(game);
    return projectHumanGame(
      state: game,
      currentActor: actor,
      legalTargets: actor?.isHuman ?? false
          ? engine.legalTargets(game, actor!)
          : const [],
      automationRunning: automationRunning,
      statusText: automationStatus,
      automationFailure: automationFailure,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && _screenActive) {
      startAutomation();
    } else {
      pauseAutomation(status: '已暂停，返回应用后继续');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> initialize() async {
    try {
      profiles = await repository.loadProfiles();
      games = await repository.loadGames();
      currentGame = games
          .where(
            (game) =>
                game.phase != GamePhase.gameOver &&
                game.phase != GamePhase.abandoned,
          )
          .firstOrNull;
      for (final game in games.where((game) => game.schemaVersion == 2)) {
        await repository.saveGame(game);
      }
    } catch (exception) {
      error = '本地数据初始化失败：$exception';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> saveProfile(ApiProfile profile, String key) async {
    await _guard(() async {
      await repository.saveProfile(profile, key);
      profiles = await repository.loadProfiles();
    });
  }

  Future<void> deleteProfile(ApiProfile profile) async {
    await _guard(() async {
      await repository.deleteProfile(profile.id);
      profiles = await repository.loadProfiles();
    });
  }

  Future<void> testProfile(ApiProfile profile, String key) async =>
      _guard(() => aiClient.testConnection(profile, key));

  Future<void> createGame({
    required int humanSeat,
    Map<int, String>? profileBySeat,
    Map<int, String>? personalityBySeat,
  }) async {
    if (profiles.isEmpty) throw StateError('请先添加至少一个 AI API 配置');
    await _guard(() async {
      currentGame = engine.createGame(
        humanSeat: humanSeat,
        profileIds: profiles.map((profile) => profile.id).toList(),
        profileBySeat: profileBySeat,
        personalityBySeat: personalityBySeat,
      );
      await _saveCurrent();
    });
  }

  void setGameScreenActive(bool active) {
    _screenActive = active;
    if (active && _foreground) {
      startAutomation();
    } else {
      pauseAutomation(status: '对局已暂停');
    }
  }

  void startAutomation() {
    final game = currentGame;
    if (!_screenActive || !_foreground || game == null || _isTerminal(game)) {
      return;
    }
    final token = ++_runToken;
    automationFailure = null;
    _failedActor = null;
    unawaited(_runAutomation(token));
  }

  void pauseAutomation({String status = '已暂停'}) {
    _runToken++;
    automationRunning = false;
    automationStatus = status;
    notifyListeners();
  }

  Future<void> advance({
    GameCommand? humanCommand,
    bool forceFallback = false,
  }) async {
    final game = currentGame;
    if (game == null) return;
    final actor = engine.currentActor(game);
    if (forceFallback && actor != null && !actor.isHuman) {
      engine.submit(game, actor, _fallback(game, actor));
    } else {
      if (actor == null || !actor.isHuman || humanCommand == null) {
        throw StateError('当前没有需要你完成的行动');
      }
      engine.submit(game, actor, humanCommand);
    }
    automationFailure = null;
    _failedActor = null;
    await _saveCurrent();
    notifyListeners();
    startAutomation();
  }

  Future<void> explodeHuman() async {
    final game = currentGame;
    if (game == null) return;
    _runToken++;
    if (!engine.explode(game, game.humanSeat)) throw StateError('当前不能自爆');
    automationFailure = null;
    await _saveCurrent();
    notifyListeners();
    startAutomation();
  }

  void retryAutomation() {
    automationFailure = null;
    _failedActor = null;
    startAutomation();
  }

  Future<void> useFallbackForFailure() async {
    final game = currentGame;
    final actor = _failedActor;
    if (game == null ||
        actor == null ||
        engine.currentActor(game)?.seat != actor.seat) {
      return;
    }
    engine.submit(game, actor, _fallback(game, actor));
    automationFailure = null;
    _failedActor = null;
    await _saveCurrent();
    notifyListeners();
    startAutomation();
  }

  Future<void> assignFailedActorProfile(String profileId) async {
    final game = currentGame;
    final actor = _failedActor;
    if (game == null || actor == null) return;
    actor.profileId = profileId;
    game.updatedAt = DateTime.now();
    automationFailure = null;
    await _saveCurrent();
    notifyListeners();
    startAutomation();
  }

  Future<void> abandonCurrentGame() async {
    if (currentGame == null) return;
    pauseAutomation();
    await _guard(() async {
      engine.abandon(currentGame!);
      await _saveCurrent();
      currentGame = null;
    });
  }

  void openGame(GameState game) {
    pauseAutomation();
    currentGame = game;
    notifyListeners();
  }

  void closeGame() {
    pauseAutomation();
    currentGame = null;
    notifyListeners();
  }

  Future<void> _runAutomation(int token) async {
    automationRunning = true;
    notifyListeners();
    try {
      while (_canRun(token)) {
        final game = currentGame!;
        if (_isTerminal(game)) break;
        final actor = engine.currentActor(game);
        if (actor?.isHuman ?? false) {
          automationStatus = '等待你的行动';
          break;
        }

        if (game.phase == GamePhase.postSpeechReaction) {
          await _runReactionWindow(game, token);
          continue;
        }
        if (game.phase == GamePhase.voteReveal) {
          automationStatus = '投票结果已公布，5 秒后继续';
          notifyListeners();
          final revision = game.revision;
          await _delay(const Duration(seconds: 5));
          if (!_canApply(token, game, revision)) return;
          engine.continueSystem(game);
          await _saveCurrent();
          notifyListeners();
          continue;
        }
        if (actor == null) {
          automationStatus = game.isNight ? '夜间行动中…' : '正在结算…';
          notifyListeners();
          engine.continueSystem(game);
          await _saveCurrent();
          notifyListeners();
          continue;
        }

        automationStatus = game.isNight ? '夜间行动中…' : _daytimeStatus(game.phase);
        notifyListeners();
        final revision = game.revision;
        try {
          final command = await _decideWithRetry(game, actor);
          if (!_canApply(token, game, revision) ||
              engine.currentActor(game)?.seat != actor.seat) {
            return;
          }
          try {
            engine.submit(game, actor, command);
          } catch (_) {
            engine.submit(game, actor, _fallback(game, actor));
          }
          await _saveCurrent();
          notifyListeners();
        } catch (exception) {
          if (!_canApply(token, game, revision)) return;
          _failedActor = actor;
          automationFailure = game.isNight
              ? '夜间 AI 调用失败：$exception'
              : 'AI 调用失败：$exception';
          automationStatus = '自动推进已暂停';
          break;
        }
      }
    } finally {
      if (token == _runToken) {
        automationRunning = false;
        notifyListeners();
      }
    }
  }

  Future<void> _runReactionWindow(GameState game, int token) async {
    final window = game.reactionWindow;
    if (window == null) {
      engine.continueSystem(game);
      await _saveCurrent();
      return;
    }
    automationStatus = '发言已通知，等待技能反应…';
    notifyListeners();
    final revision = window.revision;
    final eligibleAi = window.eligibleSeats
        .map(game.playerAt)
        .whereType<PlayerState>()
        .where((player) => !player.isHuman && player.alive)
        .toList();
    final decisionsFuture = Future.wait(
      eligibleAi.map((actor) async {
        try {
          final command = await _decideWithRetry(
            game,
            actor,
            timeoutSecondsOverride: 8,
            attempts: 1,
          );
          return MapEntry(actor.seat, command);
        } catch (_) {
          return null;
        }
      }),
    );
    await Future.wait([_delay(const Duration(seconds: 3)), decisionsFuture]);
    final decisions = await decisionsFuture;
    if (!_canApply(token, game, revision)) return;
    engine.resolveReactionCommands(
      game,
      expectedRevision: revision,
      commands: Map<int, GameCommand>.fromEntries(
        decisions.whereType<MapEntry<int, GameCommand>>(),
      ),
    );
    await _saveCurrent();
    notifyListeners();
  }

  Future<GameCommand> _decideWithRetry(
    GameState game,
    PlayerState actor, {
    int? timeoutSecondsOverride,
    int attempts = 2,
  }) async {
    final profile = profiles
        .where((profile) => profile.id == actor.profileId)
        .firstOrNull;
    if (profile == null) return _fallback(game, actor);
    final key = await repository.readApiKey(profile.id);
    Object? lastError;
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        return await aiClient.decide(
          profile: profile,
          apiKey: key,
          actor: actor,
          state: game,
          visibleContext: engine.visibleContext(game, actor),
          timeoutSecondsOverride: timeoutSecondsOverride,
        );
      } catch (exception) {
        lastError = exception;
      }
    }
    throw AiRequestException('$lastError');
  }

  GameCommand _fallback(GameState game, PlayerState actor) {
    final targets = engine.legalTargets(game, actor);
    final target = targets.isEmpty
        ? null
        : targets[_random.nextInt(targets.length)];
    return switch (game.phase) {
      GamePhase.sheriffSignup => GameCommand(
        choice: _random.nextBool() ? 'candidate' : 'skip',
      ),
      GamePhase.sheriffCampaign => const GameCommand(
        text: '我会认真听取每个人的发言，再给出判断。',
      ),
      GamePhase.speechOrderChoice => GameCommand(
        choice: _random.nextBool() ? 'clockwise' : 'counterClockwise',
      ),
      GamePhase.dayDiscussion => const GameCommand(
        text: '目前信息还不充分，我会重点关注前后逻辑不一致的发言。',
      ),
      GamePhase.lastWords => GameCommand(
        text: '请结合投票和今天的发言继续判断。',
        targetSeat: actor.role == Role.hunter && actor.deathCause != 'poison'
            ? target
            : null,
      ),
      GamePhase.nightWitch => const GameCommand(choice: 'pass'),
      _ => GameCommand(targetSeat: target, choice: 'pass'),
    };
  }

  String _daytimeStatus(GamePhase phase) => switch (phase) {
    GamePhase.sheriffSignup => 'AI 正在完成上警报名…',
    GamePhase.sheriffCampaign || GamePhase.dayDiscussion => 'AI 正在准备公开发言…',
    GamePhase.sheriffVote || GamePhase.dayVote => 'AI 正在投票…',
    GamePhase.speechOrderChoice => '警长正在选择发言方向…',
    _ => '自动推进中…',
  };

  bool _canRun(int token) =>
      token == _runToken && _screenActive && _foreground && currentGame != null;

  bool _canApply(int token, GameState game, int revision) =>
      _canRun(token) &&
      identical(currentGame, game) &&
      game.revision == revision;

  bool _isTerminal(GameState game) =>
      game.phase == GamePhase.gameOver || game.phase == GamePhase.abandoned;

  Future<void> _saveCurrent() async {
    final game = currentGame;
    if (game == null) return;
    await repository.saveGame(game);
    final index = games.indexWhere((item) => item.id == game.id);
    if (index < 0) {
      games = [game, ...games];
    } else {
      games[index] = game;
    }
  }

  Future<void> _guard(Future<void> Function() task) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await task();
    } catch (exception) {
      error = '$exception';
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
