import 'dart:convert';
import 'dart:math';

import 'package:ai_boardroom/game/game_engine.dart';
import 'package:ai_boardroom/game/models.dart';
import 'package:ai_boardroom/game/projections.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HumanGameView secrecy', () {
    test(
      'night projection exposes no internal role phase or other secrets',
      () {
        final state = _state(humanSeat: 1, humanRole: Role.villager);
        state.phase = GamePhase.nightGuard;
        state.players[1].candidate = true;
        state.logs.addAll([
          _log('public', '公开消息'),
          _log('other-secret', '2号秘密', privateTo: 2),
        ]);
        final engine = GameEngine(random: Random(1));

        final view = projectHumanGame(
          state: state,
          currentActor: engine.currentActor(state),
          legalTargets: const [],
          automationRunning: true,
          statusText: '夜间行动中…',
        );

        expect(view.phase, HumanVisiblePhase.night);
        expect(view.title, contains('夜间行动中'));
        expect(view.title, isNot(contains('守卫')));
        expect(view.action, isNull);
        expect(view.seats.every((seat) => seat.roleLabel == null), isTrue);
        expect(view.logs.map((log) => log.text), isNot(contains('2号秘密')));
      },
    );

    test('signup choices stay hidden until signup is complete', () {
      final state = _state();
      state.phase = GamePhase.sheriffSignup;
      state.players[1].candidate = true;

      final view = projectHumanGame(
        state: state,
        currentActor: state.human,
        legalTargets: const [],
        automationRunning: false,
        statusText: '等待你的行动',
      );

      expect(view.seats.every((seat) => !seat.candidate), isTrue);
    });
  });

  group('Sheriff flow and speech ordering', () {
    test('collects every signup before publishing candidates and speeches', () {
      final engine = GameEngine(random: Random(2));
      final state = _state();
      state.phase = GamePhase.sheriffSignup;

      while (state.phase == GamePhase.sheriffSignup) {
        final actor = engine.currentActor(state)!;
        engine.submit(
          state,
          actor,
          GameCommand(
            choice: const {1, 3}.contains(actor.seat) ? 'candidate' : 'skip',
          ),
        );
      }

      expect(state.phase, GamePhase.sheriffCampaign);
      expect(
        state.players
            .where((player) => player.candidate)
            .map((player) => player.seat),
        [1, 3],
      );
      expect(state.logs.last.text, contains('1 号、3 号'));
      expect(state.logs.where((log) => log.kind == 'speech'), isEmpty);
    });

    test('clockwise skips dead seats and keeps sheriff last', () {
      final engine = GameEngine(random: Random(3));
      final state = _state(humanSeat: 6);
      state.phase = GamePhase.speechOrderChoice;
      state.playerAt(6)!.sheriff = true;
      state.playerAt(7)!.alive = false;
      state.playerAt(10)!.alive = false;

      engine.submit(
        state,
        state.playerAt(6)!,
        const GameCommand(choice: 'clockwise'),
      );

      expect(state.phase, GamePhase.dayDiscussion);
      expect(state.speechOrderPlan!.orderedSeats.first, 8);
      expect(state.speechOrderPlan!.orderedSeats.last, 6);
      expect(state.speechOrderPlan!.orderedSeats, isNot(contains(7)));
      expect(state.speechOrderPlan!.orderedSeats, isNot(contains(10)));
    });

    test('counter-clockwise starts beside sheriff and keeps sheriff last', () {
      final engine = GameEngine(random: Random(4));
      final state = _state(humanSeat: 6);
      state.phase = GamePhase.speechOrderChoice;
      state.playerAt(6)!.sheriff = true;
      state.playerAt(5)!.alive = false;

      engine.submit(
        state,
        state.playerAt(6)!,
        const GameCommand(choice: 'counterClockwise'),
      );

      expect(state.speechOrderPlan!.orderedSeats.first, 4);
      expect(state.speechOrderPlan!.orderedSeats.last, 6);
    });

    test('without sheriff publishes a random complete alive order', () {
      final engine = GameEngine(random: Random(5));
      final state = _state();
      state.phase = GamePhase.speechOrderChoice;
      state.playerAt(3)!.alive = false;

      engine.continueSystem(state);

      expect(state.phase, GamePhase.dayDiscussion);
      expect(state.speechOrderPlan!.sheriffSeat, isNull);
      expect(
        state.speechOrderPlan!.orderedSeats.toSet(),
        state.alivePlayers.map((p) => p.seat).toSet(),
      );
      expect(state.logs.last.text, contains('随机'));
    });
  });

  group('Speech reactions and explosion', () {
    test('publishes speech but only a human wolf may react with explosion', () {
      final engine = GameEngine(random: Random(6));
      final state = _state(humanSeat: 1, humanRole: Role.werewolf);
      state.phase = GamePhase.dayDiscussion;
      state.speechOrderPlan = SpeechOrderPlan(
        direction: SpeechDirection.clockwise,
        startSeat: 1,
        orderedSeats: state.players.map((player) => player.seat).toList(),
      );

      engine.submit(state, state.playerAt(1)!, const GameCommand(text: '公开发言'));

      expect(state.phase, GamePhase.postSpeechReaction);
      expect(state.logs.last.text, '公开发言');
      expect(state.reactionWindow!.event.speakerSeat, 1);
      expect(state.reactionWindow!.eligibleSeats, [1]);
      final revision = state.revision;
      expect(
        engine.resolveReactionWindow(
          state,
          expectedRevision: revision,
          explodingSeats: const [],
        ),
        isTrue,
      );
      expect(state.phase, GamePhase.dayDiscussion);
      expect(engine.currentActor(state)!.seat, 2);
    });

    test(
      'human explosion tears sheriff badge, starts night and rejects stale response',
      () {
        final engine = GameEngine(random: Random(7));
        final state = _state(humanSeat: 1, humanRole: Role.werewolf);
        state.phase = GamePhase.dayDiscussion;
        state.speechOrderPlan = SpeechOrderPlan(
          direction: SpeechDirection.clockwise,
          startSeat: 5,
          orderedSeats: state.players.map((player) => player.seat).toList(),
        );
        state.playerAt(1)!.sheriff = true;
        engine.submit(
          state,
          state.playerAt(1)!,
          const GameCommand(text: '准备自爆'),
        );
        final staleRevision = state.revision;

        expect(
          engine.explode(state, 1, expectedRevision: staleRevision),
          isTrue,
        );
        expect(state.playerAt(1)!.alive, isFalse);
        expect(state.playerAt(1)!.sheriff, isFalse);
        expect(state.isNight, isTrue);
        expect(state.logs.any((log) => log.text.contains('自动撕毁警徽')), isTrue);
        expect(
          engine.resolveReactionWindow(
            state,
            expectedRevision: staleRevision,
            explodingSeats: const [2],
          ),
          isFalse,
        );
      },
    );

    test('next-night context keeps public history and only viewer secrets', () {
      final engine = GameEngine(random: Random(8));
      final state = _state();
      state.phase = GamePhase.dayDiscussion;
      state.logs.addAll([
        _log('speech', '公开推理', seat: 5),
        _log('mine', '2号私密结果', privateTo: 2),
        _log('other', '3号私密结果', privateTo: 3),
      ]);
      expect(engine.explode(state, 1), isTrue);

      final history = engine.visibleContext(state, state.playerAt(2)!).history;
      final text = history.toString();
      expect(text, contains('公开推理'));
      expect(text, contains('1 号狼人自爆'));
      expect(text, contains('2号私密结果'));
      expect(text, isNot(contains('3号私密结果')));
    });
  });

  group('Vote publication and persistence', () {
    test(
      'publishes each ballot, abstention and sheriff 1.5 weight before resolution',
      () {
        final engine = GameEngine(random: Random(9));
        final state = _state();
        state.phase = GamePhase.dayVote;
        state.playerAt(1)!.sheriff = true;

        while (engine.currentActor(state) != null) {
          final actor = engine.currentActor(state)!;
          final target = actor.seat == 2 ? null : 2;
          engine.submit(state, actor, GameCommand(targetSeat: target));
        }

        expect(state.phase, GamePhase.voteReveal);
        expect(state.publishedVoteResult!.votes[2], isNull);
        expect(state.publishedVoteResult!.tallies[2], 11.5);
        expect(state.logs.last.kind, 'voteSummary');
        expect(state.logs.last.text, contains('2号→弃票'));

        final restored = GameState.decode(state.encode());
        expect(restored.phase, GamePhase.voteReveal);
        expect(restored.publishedVoteResult!.tallies[2], 11.5);
        expect(restored.logs.last.text, state.logs.last.text);

        engine.continueSystem(restored);
        expect(restored.playerAt(2)!.alive, isFalse);
      },
    );
  });

  test('migrates version 1 sheriff campaign saves to fresh signup', () {
    final state = _state();
    state.phase = GamePhase.sheriffCampaign;
    state.actorCursor = 4;
    state.players[1].candidate = true;
    final json = state.toJson()..remove('schemaVersion');

    final restored = GameState.decode(jsonEncode(json));

    expect(restored.schemaVersion, 2);
    expect(restored.phase, GamePhase.sheriffSignup);
    expect(restored.actorCursor, 0);
    expect(restored.players.every((player) => !player.candidate), isTrue);
  });
}

GameState _state({int humanSeat = 12, Role humanRole = Role.villager}) {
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
  roles[humanSeat - 1] = humanRole;
  if (humanRole != Role.guard && !roles.contains(Role.guard)) {
    roles[10] = Role.guard;
  }
  final now = DateTime(2026, 6, 20);
  return GameState(
    id: 'test',
    createdAt: now,
    updatedAt: now,
    players: List.generate(12, (index) {
      final seat = index + 1;
      return PlayerState(
        seat: seat,
        name: seat == humanSeat ? '你' : '$seat号',
        role: roles[index],
        isHuman: seat == humanSeat,
        personality: '测试人格',
        profileId: seat == humanSeat ? null : 'p1',
      );
    }),
    humanSeat: humanSeat,
    phase: GamePhase.roleReveal,
    logs: [],
  );
}

GameLog _log(String id, String text, {int? seat, int? privateTo}) => GameLog(
  id: id,
  text: text,
  kind: privateTo == null ? 'system' : 'private',
  day: 1,
  createdAt: DateTime(2026, 6, 20),
  seat: seat,
  privateToSeat: privateTo,
);
