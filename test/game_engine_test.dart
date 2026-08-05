import 'dart:convert';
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
      final history = context.history;

      expect(history.toString(), isNot(contains('另一个人的秘密')));
      expect(context.toJson().containsKey('players'), isFalse);
    });

    test('visible context keeps every seat private by construction', () {
      final engine = GameEngine(random: Random(9));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      state.phase = GamePhase.nightWolf;
      state.guardTarget = 2;
      state.wolfTarget = 3;
      state.savedTarget = 4;
      state.poisonTarget = 5;
      state.seerTarget = 6;
      state.logs = [
        GameLog(
          id: 'public',
          text: '公开信息',
          kind: 'system',
          day: 1,
          createdAt: DateTime(2026),
        ),
        for (final player in state.players)
          GameLog(
            id: 'secret-${player.seat}',
            text: '仅${player.seat}号可见',
            kind: 'private',
            day: 1,
            createdAt: DateTime(2026),
            privateToSeat: player.seat,
          ),
      ];
      final wolves = state.players.where(
        (player) => player.role == Role.werewolf,
      );
      final firstWolf = wolves.first;
      final target = state.players.firstWhere(
        (player) => player.role != Role.werewolf,
      );
      state.voteMap = {firstWolf.seat: target.seat};

      for (final viewer in state.players) {
        final context = engine.visibleContext(state, viewer);
        final encoded = jsonEncode(context.toJson());
        expect(encoded, contains('仅${viewer.seat}号可见'));
        for (final other in state.players.where((p) => p.seat != viewer.seat)) {
          expect(encoded, isNot(contains('仅${other.seat}号可见')));
        }
        for (final hiddenKey in const [
          'players',
          'guardTarget',
          'wolfTarget',
          'savedTarget',
          'poisonTarget',
          'seerTarget',
          'voteMap',
          'pendingDeaths',
        ]) {
          expect(context.toJson().containsKey(hiddenKey), isFalse);
        }
        if (viewer.role == Role.werewolf) {
          expect(context.wolfTeammates, isNot(contains(viewer.seat)));
          expect(
            context.wolfTeammates,
            wolves
                .where((player) => player.seat != viewer.seat)
                .map((player) => player.seat)
                .toList(),
          );
        } else {
          expect(context.wolfTeammates, isNull);
          expect(context.wolfTeamProposals, isNull);
        }
      }
    });

    test('wolves share only teammate night proposals', () {
      final engine = GameEngine(random: Random(10));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      final wolves = state.players
          .where((player) => player.role == Role.werewolf)
          .toList();
      final target = state.players.firstWhere(
        (player) => player.role != Role.werewolf,
      );
      state.phase = GamePhase.nightWolf;
      state.voteMap = {wolves.first.seat: target.seat};

      final teammateContext = engine.visibleContext(state, wolves[1]);
      final townContext = engine.visibleContext(state, target);

      expect(teammateContext.wolfTeamProposals, {
        wolves.first.seat: target.seat,
      });
      expect(townContext.wolfTeamProposals, isNull);
      expect(townContext.toJson().containsKey('wolfTeamProposals'), isFalse);
    });

    test('signup choices are omitted until signup is complete', () {
      final engine = GameEngine(random: Random(11));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      state.phase = GamePhase.sheriffSignup;
      state.playerAt(2)!.candidate = true;

      final duringSignup = engine.visibleContext(state, state.playerAt(3)!);
      expect(duringSignup.candidateSeats, isNull);
      expect(duringSignup.toJson().containsKey('candidateSeats'), isFalse);

      state.phase = GamePhase.sheriffCampaign;
      final afterSignup = engine.visibleContext(state, state.playerAt(2)!);
      expect(afterSignup.candidateSeats, [2]);
    });

    test('AI command validation rejects illegal targets and choices', () {
      final engine = GameEngine(random: Random(12));
      final state = engine.createGame(humanSeat: 1, profileIds: const ['p1']);
      state.phase = GamePhase.sheriffSignup;
      state.actorCursor = 1;
      final actor = state.playerAt(2)!;

      expect(
        engine
            .validateAiCommand(
              state,
              actor,
              const GameCommand(choice: 'explode'),
            )
            .isValid,
        isFalse,
      );

      state.phase = GamePhase.dayVote;
      expect(
        engine
            .validateAiCommand(state, actor, const GameCommand(targetSeat: 99))
            .isValid,
        isFalse,
      );
      expect(
        engine.validateAiCommand(state, actor, const GameCommand()).isValid,
        isTrue,
      );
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
