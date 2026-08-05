import 'dart:math';

import 'package:ai_boardroom/game/game_engine.dart';
import 'package:ai_boardroom/game/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GameEngine', () {
    test('creates the fixed 12-player role deck and one human', () {
      final state = GameEngine(
        random: Random(7),
      ).createGame(humanSeat: 6, profileIds: const ['p1']);

      expect(state.players, hasLength(12));
      expect(state.players.where((p) => p.isHuman).single.seat, 6);
      expect(state.players.where((p) => p.role == Role.werewolf), hasLength(4));
      expect(state.players.where((p) => p.role == Role.villager), hasLength(4));
      expect(state.players.where((p) => p.role == Role.seer), hasLength(1));
      expect(state.players.where((p) => p.role == Role.witch), hasLength(1));
      expect(state.players.where((p) => p.role == Role.hunter), hasLength(1));
      expect(state.players.where((p) => p.role == Role.guard), hasLength(1));
    });

    test('keeps per-seat model and custom personality assignments', () {
      final state = GameEngine(random: Random(8)).createGame(
        humanSeat: 1,
        profileIds: const ['default'],
        profileBySeat: const {2: 'special-model'},
        personalityBySeat: const {2: '只用简短句子发言'},
      );

      expect(state.playerAt(2)!.profileId, 'special-model');
      expect(state.playerAt(2)!.personality, '只用简短句子发言');
      expect(state.human.profileId, isNull);
    });

    test('does not expose private logs belonging to another seat', () {
      final engine = GameEngine(random: Random(1));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      state.logs = [
        ...state.logs,
        GameLog(
          id: 'secret',
          text: '另一个人的秘密',
          kind: 'private',
          day: 1,
          createdAt: DateTime(2026),
          privateToSeat: 2,
        ),
      ];

      final context = engine.visibleContext(state, state.human);
      final history = context['history']! as List;

      expect(history.toString(), isNot(contains('另一个人的秘密')));
      expect(context.containsKey('players'), isFalse);
    });

    test('guard cannot protect the previous target on consecutive nights', () {
      final engine = GameEngine(random: Random(2));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      final guard = state.players.firstWhere((p) => p.role == Role.guard);
      state.phase = GamePhase.nightGuard;
      state.lastGuardTarget = 4;

      expect(engine.legalTargets(state, guard), isNot(contains(4)));
    });

    test('same target dies when guarded and healed', () {
      final engine = GameEngine(random: Random(3));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      final victim = state.players
          .firstWhere((p) => p.role != Role.werewolf)
          .seat;
      state.phase = GamePhase.dawn;
      state.wolfTarget = victim;
      state.guardTarget = victim;
      state.savedTarget = victim;

      engine.continueSystem(state);

      expect(state.playerAt(victim)!.alive, isFalse);
    });

    test('poisoned hunter cannot choose a shooting target', () {
      final engine = GameEngine(random: Random(4));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      final hunter = state.players.firstWhere((p) => p.role == Role.hunter);
      hunter.alive = false;
      hunter.deathCause = 'poison';
      state.phase = GamePhase.lastWords;
      state.pendingDeaths = [hunter.seat];

      expect(engine.legalTargets(state, hunter), isEmpty);
    });

    test('state survives JSON round trip', () {
      final state = GameEngine(
        random: Random(5),
      ).createGame(humanSeat: 3, profileIds: const ['p1', 'p2']);
      state.phase = GamePhase.dayDiscussion;
      state.players[2].sheriff = true;

      final restored = GameState.decode(state.encode());

      expect(restored.id, state.id);
      expect(restored.phase, GamePhase.dayDiscussion);
      expect(restored.players[2].sheriff, isTrue);
      expect(restored.humanSeat, 3);
    });
  });
}
