import 'dart:async';
import 'dart:math';

import 'package:ai_boardroom/ai/openai_client.dart';
import 'package:ai_boardroom/app_controller.dart';
import 'package:ai_boardroom/data/app_repository.dart';
import 'package:ai_boardroom/game/game_engine.dart';
import 'package:ai_boardroom/game/models.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('automates every night role until the next human decision', () async {
    final state = _state();
    state.phase = GamePhase.nightGuard;
    final repository = _MemoryRepository();
    final ai = _FakeAi();
    final controller = _controller(state, repository, ai);

    controller.setGameScreenActive(true);
    await _waitUntil(
      () =>
          state.phase == GamePhase.sheriffSignup &&
          controller.currentActor?.isHuman == true,
    );

    expect(controller.currentActor!.seat, state.humanSeat);
    expect(
      ai.phases,
      containsAll(<GamePhase>[
        GamePhase.nightGuard,
        GamePhase.nightWolf,
        GamePhase.nightWitch,
        GamePhase.nightSeer,
      ]),
    );
    expect(repository.saved, isNotEmpty);
    controller.pauseAutomation();
    controller.dispose();
  });

  test(
    'keeps a published AI speech visible for at least three seconds',
    () async {
      final state = _state();
      state.phase = GamePhase.dayDiscussion;
      state.speechOrderPlan = const SpeechOrderPlan(
        direction: SpeechDirection.clockwise,
        startSeat: 1,
        orderedSeats: [1, 5],
      );
      final threeSecondGate = Completer<void>();
      final delays = <Duration>[];
      final controller = _controller(
        state,
        _MemoryRepository(),
        _FakeAi(),
        delay: (duration) {
          delays.add(duration);
          return duration == const Duration(seconds: 3)
              ? threeSecondGate.future
              : Future.value();
        },
      );

      controller.setGameScreenActive(true);
      await _waitUntil(() => delays.contains(const Duration(seconds: 3)));

      expect(state.phase, GamePhase.postSpeechReaction);
      expect(state.logs.last.kind, 'speech');
      threeSecondGate.complete();
      await _waitUntil(() => controller.currentActor?.isHuman == true);
      expect(controller.currentActor!.seat, 5);
      controller.pauseAutomation();
      controller.dispose();
    },
  );

  test(
    'holds vote reveal for five seconds before applying the result',
    () async {
      final state = _state();
      state.phase = GamePhase.voteReveal;
      state.publishedVoteResult = PublishedVoteResult(
        kind: VoteKind.exile,
        votes: const {1: 2, 2: null},
        tallies: const {2: 1},
        tied: false,
        winnerSeat: 2,
        createdAt: DateTime(2026, 6, 20),
      );
      final fiveSecondGate = Completer<void>();
      final delays = <Duration>[];
      final controller = _controller(
        state,
        _MemoryRepository(),
        _FakeAi(),
        delay: (duration) {
          delays.add(duration);
          return duration == const Duration(seconds: 5)
              ? fiveSecondGate.future
              : Future.value();
        },
      );

      controller.setGameScreenActive(true);
      await _waitUntil(() => delays.contains(const Duration(seconds: 5)));
      expect(state.phase, GamePhase.voteReveal);
      expect(state.playerAt(2)!.alive, isTrue);

      fiveSecondGate.complete();
      await _waitUntil(() => state.phase != GamePhase.voteReveal);
      expect(state.playerAt(2)!.alive, isFalse);
      controller.pauseAutomation();
      controller.dispose();
    },
  );

  test('backgrounding invalidates an in-flight AI response', () async {
    final state = _state();
    state.phase = GamePhase.nightGuard;
    final blocked = Completer<GameCommand>();
    final ai = _FakeAi(blockNext: blocked);
    final controller = _controller(state, _MemoryRepository(), ai);
    final revision = state.revision;

    controller.setGameScreenActive(true);
    await _waitUntil(() => ai.phases.isNotEmpty);
    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    blocked.complete(const GameCommand(targetSeat: 1));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(state.phase, GamePhase.nightGuard);
    expect(state.revision, revision);
    expect(controller.automationRunning, isFalse);
    controller.dispose();
  });
}

AppController _controller(
  GameState state,
  _MemoryRepository repository,
  _FakeAi ai, {
  AutomationDelay? delay,
}) {
  final controller = AppController(
    repository: repository,
    engine: GameEngine(random: Random(12)),
    aiClient: ai,
    delay: delay ?? (_) => Future.value(),
  );
  controller.profiles = const [
    ApiProfile(
      id: 'p1',
      name: 'fake',
      baseUrl: 'https://example.com/v1',
      model: 'fake-model',
    ),
  ];
  controller.games = [state];
  controller.currentGame = state;
  controller.loading = false;
  return controller;
}

class _MemoryRepository extends AppRepository {
  final List<String> saved = [];

  @override
  Future<String> readApiKey(String profileId) async => 'test-key';

  @override
  Future<void> saveGame(GameState game) async {
    saved.add(game.encode());
  }
}

class _FakeAi extends OpenAiCompatibleClient {
  _FakeAi({this.blockNext});

  Completer<GameCommand>? blockNext;
  final List<GamePhase> phases = [];

  @override
  Future<GameCommand> decide({
    required ApiProfile profile,
    required String apiKey,
    required PlayerState actor,
    required GameState state,
    required Map<String, Object?> visibleContext,
    int? timeoutSecondsOverride,
  }) async {
    phases.add(state.phase);
    final blocked = blockNext;
    if (blocked != null) {
      blockNext = null;
      return blocked.future;
    }
    final targets =
        (visibleContext['legalTargets'] as List?)?.cast<int>() ?? const [];
    return switch (state.phase) {
      GamePhase.nightGuard ||
      GamePhase.nightWolf ||
      GamePhase.nightSeer => GameCommand(targetSeat: targets.firstOrNull),
      GamePhase.nightWitch => const GameCommand(choice: 'pass'),
      GamePhase.sheriffSignup => const GameCommand(choice: 'skip'),
      GamePhase.sheriffCampaign ||
      GamePhase.dayDiscussion => const GameCommand(text: '这是公开测试发言。'),
      GamePhase.sheriffVote ||
      GamePhase.dayVote => GameCommand(targetSeat: targets.firstOrNull),
      GamePhase.speechOrderChoice => const GameCommand(choice: 'clockwise'),
      GamePhase.postSpeechReaction => const GameCommand(choice: 'pass'),
      _ => const GameCommand(choice: 'pass'),
    };
  }
}

GameState _state() {
  final roles = <Role>[
    Role.werewolf,
    Role.werewolf,
    Role.werewolf,
    Role.werewolf,
    Role.villager,
    Role.villager,
    Role.villager,
    Role.villager,
    Role.seer,
    Role.witch,
    Role.hunter,
    Role.guard,
  ];
  final now = DateTime(2026, 6, 20);
  return GameState(
    id: 'automation-test',
    createdAt: now,
    updatedAt: now,
    players: List.generate(12, (index) {
      final seat = index + 1;
      return PlayerState(
        seat: seat,
        name: seat == 5 ? '你' : '$seat号',
        role: roles[index],
        isHuman: seat == 5,
        personality: '测试人格',
        profileId: seat == 5 ? null : 'p1',
      );
    }),
    humanSeat: 5,
    phase: GamePhase.roleReveal,
    logs: [],
  );
}

Future<void> _waitUntil(bool Function() predicate) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('automation test condition was not reached');
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}
