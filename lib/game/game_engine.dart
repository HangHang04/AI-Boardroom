import 'dart:math';

import '../ai/ai_models.dart';
import 'models.dart';

class GameCommand {
  const GameCommand({this.text, this.targetSeat, this.choice});
  final String? text;
  final int? targetSeat;
  final String? choice;
}

class CommandValidationResult {
  const CommandValidationResult._(this.isValid, this.message);

  const CommandValidationResult.valid() : this._(true, null);

  const CommandValidationResult.invalid(String message)
    : this._(false, message);

  final bool isValid;
  final String? message;
}

abstract interface class ReactionHandler {
  ReactionKind get kind;

  bool canReact(GameState state, PlayerState actor, SpeechPublishedEvent event);

  bool accepts(GameCommand command);

  bool resolve(
    GameEngine engine,
    GameState state,
    int seat,
    int expectedRevision,
  );
}

class WolfExplosionReaction implements ReactionHandler {
  const WolfExplosionReaction();

  @override
  ReactionKind get kind => ReactionKind.wolfExplode;

  @override
  bool canReact(
    GameState state,
    PlayerState actor,
    SpeechPublishedEvent event,
  ) =>
      actor.isHuman &&
      actor.alive &&
      actor.role == Role.werewolf &&
      state.isDaytime;

  @override
  bool accepts(GameCommand command) => command.choice == 'explode';

  @override
  bool resolve(
    GameEngine engine,
    GameState state,
    int seat,
    int expectedRevision,
  ) => engine.explode(state, seat, expectedRevision: expectedRevision);
}

class GameEngine {
  GameEngine({Random? random, List<ReactionHandler>? reactionHandlers})
    : _random = random ?? Random.secure(),
      _reactionHandlers = List.unmodifiable(
        reactionHandlers ?? const [WolfExplosionReaction()],
      );

  final Random _random;
  final List<ReactionHandler> _reactionHandlers;

  static const _names = [
    '林深',
    '苏晴',
    '陈默',
    '周扬',
    '叶笙',
    '顾言',
    '温宁',
    '陆离',
    '沈溪',
    '白屿',
    '许墨',
    '江临',
  ];
  static const _personalities = [
    '冷静谨慎，发言短而有依据',
    '直觉敏锐，敢于质疑强势玩家',
    '逻辑严密，会复盘每轮发言',
    '温和克制，擅长观察矛盾',
    '主动带队，但不会重复空话',
    '善于伪装，表达自然有层次',
  ];

  GameState createGame({
    required int humanSeat,
    required List<String> profileIds,
    Map<int, String>? profileBySeat,
    Map<int, String>? personalityBySeat,
  }) {
    if (humanSeat < 1 || humanSeat > 12) {
      throw ArgumentError('真人座位必须在 1 到 12 之间');
    }
    if (profileIds.isEmpty) throw ArgumentError('至少需要一个 AI 配置');
    final roles = <Role>[
      ...List.filled(4, Role.werewolf),
      ...List.filled(4, Role.villager),
      Role.seer,
      Role.witch,
      Role.hunter,
      Role.guard,
    ]..shuffle(_random);
    final now = DateTime.now();
    final players = List.generate(12, (index) {
      final seat = index + 1;
      return PlayerState(
        seat: seat,
        name: seat == humanSeat ? '你' : _names[index],
        role: roles[index],
        isHuman: seat == humanSeat,
        personality:
            personalityBySeat?[seat] ??
            _personalities[index % _personalities.length],
        profileId: seat == humanSeat
            ? null
            : profileBySeat?[seat] ?? profileIds[index % profileIds.length],
      );
    });
    final state = GameState(
      id: 'game_${now.microsecondsSinceEpoch}',
      createdAt: now,
      updatedAt: now,
      players: players,
      humanSeat: humanSeat,
      phase: GamePhase.roleReveal,
      logs: [],
    );
    _log(
      state,
      '你的身份是 ${state.human.role.label}。',
      kind: 'private',
      privateTo: humanSeat,
    );
    if (state.human.role == Role.werewolf) {
      final mates = players
          .where((player) => player.role == Role.werewolf && !player.isHuman)
          .map((player) => '${player.seat} 号')
          .join('、');
      _log(state, '你的狼人队友是 $mates。', kind: 'private', privateTo: humanSeat);
    }
    _log(state, '十二人已入席。确认身份后，第一夜开始。', kind: 'system');
    return state;
  }

  List<PlayerState> actors(GameState state) => switch (state.phase) {
    GamePhase.roleReveal => [state.human],
    GamePhase.nightGuard =>
      state.alivePlayers.where((player) => player.role == Role.guard).toList(),
    GamePhase.nightWolf =>
      state.alivePlayers
          .where((player) => player.role == Role.werewolf)
          .toList(),
    GamePhase.nightWitch =>
      state.alivePlayers.where((player) => player.role == Role.witch).toList(),
    GamePhase.nightSeer =>
      state.alivePlayers.where((player) => player.role == Role.seer).toList(),
    GamePhase.sheriffSignup => state.alivePlayers,
    GamePhase.sheriffCampaign =>
      state.alivePlayers.where((player) => player.candidate).toList(),
    GamePhase.sheriffVote =>
      state.alivePlayers.where((player) => !player.candidate).toList(),
    GamePhase.speechOrderChoice =>
      state.alivePlayers.where((player) => player.sheriff).toList(),
    GamePhase.dayDiscussion =>
      (state.speechOrderPlan?.orderedSeats ??
              state.alivePlayers.map((player) => player.seat))
          .map(state.playerAt)
          .whereType<PlayerState>()
          .where((player) => player.alive)
          .toList(),
    GamePhase.dayVote => state.alivePlayers,
    GamePhase.lastWords =>
      state.pendingDeaths.map(state.playerAt).whereType<PlayerState>().toList(),
    GamePhase.badgeTransfer =>
      state.players.where((player) => player.sheriff).toList(),
    _ => const [],
  };

  PlayerState? currentActor(GameState state) {
    final list = actors(state);
    return state.actorCursor >= 0 && state.actorCursor < list.length
        ? list[state.actorCursor]
        : null;
  }

  List<int> legalTargets(GameState state, PlayerState actor) {
    final otherAlive = state.alivePlayers
        .where((player) => player.seat != actor.seat)
        .map((player) => player.seat)
        .toList();
    return switch (state.phase) {
      GamePhase.nightGuard =>
        state.lastGuardTarget == null
            ? state.alivePlayers.map((player) => player.seat).toList()
            : state.alivePlayers
                  .where((player) => player.seat != state.lastGuardTarget)
                  .map((player) => player.seat)
                  .toList(),
      GamePhase.nightWolf =>
        otherAlive
            .where((seat) => state.playerAt(seat)?.role != Role.werewolf)
            .toList(),
      GamePhase.nightWitch => otherAlive,
      GamePhase.nightSeer => otherAlive,
      GamePhase.sheriffVote =>
        state.alivePlayers
            .where((player) => player.candidate)
            .map((player) => player.seat)
            .toList(),
      GamePhase.dayVote => otherAlive,
      GamePhase.lastWords
          when actor.role == Role.hunter && actor.deathCause != 'poison' =>
        state.alivePlayers.map((player) => player.seat).toList(),
      GamePhase.badgeTransfer => otherAlive,
      _ => const [],
    };
  }

  CommandValidationResult validateAiCommand(
    GameState state,
    PlayerState actor,
    GameCommand command,
  ) {
    if (actor.isHuman) {
      return const CommandValidationResult.invalid('AI 校验不能用于真人玩家');
    }
    if (currentActor(state)?.seat != actor.seat) {
      return const CommandValidationResult.invalid('当前不是该 AI 的行动轮次');
    }
    final targets = legalTargets(state, actor);
    if (command.targetSeat != null && !targets.contains(command.targetSeat)) {
      return CommandValidationResult.invalid(
        'targetSeat=${command.targetSeat} 不在 legalTargets 中',
      );
    }
    final hasText = command.text?.trim().isNotEmpty ?? false;
    final hasChoice = command.choice != null;
    final hasTarget = command.targetSeat != null;

    return switch (state.phase) {
      GamePhase.nightGuard || GamePhase.nightWolf || GamePhase.nightSeer =>
        hasText || hasChoice
            ? const CommandValidationResult.invalid('该阶段只允许 targetSeat')
            : const CommandValidationResult.valid(),
      GamePhase.nightWitch => _validateAiWitchCommand(
        state,
        actor,
        command,
        hasText: hasText,
        hasTarget: hasTarget,
      ),
      GamePhase.sheriffSignup =>
        hasText ||
                hasTarget ||
                !const {'candidate', 'skip'}.contains(command.choice)
            ? const CommandValidationResult.invalid(
                '上警报名只允许 choice=candidate 或 skip',
              )
            : const CommandValidationResult.valid(),
      GamePhase.sheriffCampaign || GamePhase.dayDiscussion =>
        !hasText || hasChoice || hasTarget
            ? const CommandValidationResult.invalid('公开发言只允许非空 text')
            : const CommandValidationResult.valid(),
      GamePhase.sheriffVote || GamePhase.dayVote =>
        hasText || hasChoice
            ? const CommandValidationResult.invalid('投票只允许 targetSeat')
            : const CommandValidationResult.valid(),
      GamePhase.speechOrderChoice =>
        hasText ||
                hasTarget ||
                !const {
                  'clockwise',
                  'counterClockwise',
                }.contains(command.choice)
            ? const CommandValidationResult.invalid(
                '发言方向只允许 clockwise 或 counterClockwise',
              )
            : const CommandValidationResult.valid(),
      GamePhase.lastWords => _validateAiLastWordsCommand(
        actor,
        command,
        targets,
        hasText: hasText,
        hasChoice: hasChoice,
      ),
      GamePhase.badgeTransfer =>
        hasText || hasChoice
            ? const CommandValidationResult.invalid('警徽处理只允许 targetSeat')
            : const CommandValidationResult.valid(),
      _ => const CommandValidationResult.invalid('当前阶段不接受 AI 行动'),
    };
  }

  bool isHumanDecisionRequired(GameState state) =>
      currentActor(state)?.isHuman ?? false;

  bool canExplode(GameState state, int seat) {
    final player = state.playerAt(seat);
    return player != null &&
        player.alive &&
        player.role == Role.werewolf &&
        state.isDaytime;
  }

  void submit(GameState state, PlayerState actor, GameCommand command) {
    if (currentActor(state)?.seat != actor.seat) {
      throw StateError('当前不是该玩家的行动轮次');
    }
    final targets = legalTargets(state, actor);
    if (command.targetSeat != null && !targets.contains(command.targetSeat)) {
      throw StateError('目标不合法');
    }

    switch (state.phase) {
      case GamePhase.roleReveal:
        _log(state, '夜色降临，所有人闭眼。', kind: 'system');
      case GamePhase.nightGuard:
        state.guardTarget = command.targetSeat;
        _log(
          state,
          command.targetSeat == null
              ? '你选择空守。'
              : '你守护了 ${command.targetSeat} 号。',
          kind: 'private',
          privateTo: actor.seat,
        );
      case GamePhase.nightWolf:
        state.voteMap[actor.seat] = command.targetSeat;
        _log(
          state,
          command.targetSeat == null
              ? '你放弃了夜间袭击意见。'
              : '你建议袭击 ${command.targetSeat} 号。',
          kind: 'private',
          privateTo: actor.seat,
        );
      case GamePhase.nightWitch:
        _submitWitch(state, actor, command);
      case GamePhase.nightSeer:
        if (command.targetSeat != null) {
          state.seerTarget = command.targetSeat;
          final role = state.playerAt(command.targetSeat)!.role;
          _log(
            state,
            '${command.targetSeat} 号属于${role.alignment == TeamAlignment.wolves ? '狼人' : '好人'}阵营。',
            kind: 'private',
            privateTo: actor.seat,
          );
        }
      case GamePhase.sheriffSignup:
        actor.candidate = command.choice == 'candidate';
      case GamePhase.sheriffCampaign:
        _publishSpeech(
          state,
          actor,
          _cleanSpeech(command.text, '我会根据现有信息争取警长。'),
        );
        return;
      case GamePhase.sheriffVote:
        state.voteMap[actor.seat] = command.targetSeat;
      case GamePhase.speechOrderChoice:
        final direction = command.choice == 'counterClockwise'
            ? SpeechDirection.counterClockwise
            : SpeechDirection.clockwise;
        _setSpeechOrder(state, direction, sheriff: actor);
        state.phase = GamePhase.dayDiscussion;
        state.actorCursor = 0;
        _touch(state);
        return;
      case GamePhase.dayDiscussion:
        _publishSpeech(state, actor, _cleanSpeech(command.text, '我暂时没有更多信息。'));
        return;
      case GamePhase.dayVote:
        state.voteMap[actor.seat] = command.targetSeat;
      case GamePhase.lastWords:
        _log(
          state,
          _cleanSpeech(command.text, '我没有遗言。'),
          kind: 'speech',
          seat: actor.seat,
        );
        if (actor.role == Role.hunter &&
            actor.deathCause != 'poison' &&
            command.targetSeat != null) {
          final target = state.playerAt(command.targetSeat)!;
          target.alive = false;
          target.deathCause = 'hunter';
          state.pendingDeaths = [...state.pendingDeaths, target.seat];
          _log(state, '猎人开枪带走了 ${target.seat} 号。', kind: 'system');
        }
      case GamePhase.badgeTransfer:
        actor.sheriff = false;
        if (command.targetSeat == null) {
          _log(state, '警徽被撕毁。', kind: 'system');
        } else {
          state.playerAt(command.targetSeat)!.sheriff = true;
          _log(state, '警徽移交给 ${command.targetSeat} 号。', kind: 'system');
        }
      default:
        throw StateError('当前阶段不接受玩家行动');
    }

    state.actorCursor++;
    _touch(state);
    if (state.actorCursor >= actors(state).length) _finishPhase(state);
  }

  void continueSystem(GameState state) {
    if (currentActor(state) != null) throw StateError('仍有玩家尚未行动');
    switch (state.phase) {
      case GamePhase.dawn:
        _resolveDawn(state);
      case GamePhase.voteReveal:
        _resolvePublishedVote(state);
      case GamePhase.speechOrderChoice:
        _setRandomSpeechOrder(state);
        state.phase = GamePhase.dayDiscussion;
      case GamePhase.postSpeechReaction:
        resolveReactionWindow(
          state,
          expectedRevision: state.reactionWindow?.revision ?? -1,
          explodingSeats: const [],
        );
        return;
      default:
        _finishPhase(state);
    }
    _touch(state);
  }

  bool resolveReactionWindow(
    GameState state, {
    required int expectedRevision,
    required List<int> explodingSeats,
  }) {
    final window = state.reactionWindow;
    if (window == null ||
        window.revision != expectedRevision ||
        state.revision != expectedRevision) {
      return false;
    }
    final validExplosion =
        explodingSeats
            .where(
              (seat) =>
                  window.eligibleSeats.contains(seat) &&
                  canExplode(state, seat),
            )
            .toList()
          ..sort();
    if (validExplosion.isNotEmpty) {
      explode(state, validExplosion.first, expectedRevision: expectedRevision);
      return true;
    }
    state.phase = window.returnPhase;
    state.actorCursor = window.returnCursor;
    state.reactionWindow = null;
    _touch(state);
    if (state.actorCursor >= actors(state).length) _finishPhase(state);
    return true;
  }

  bool resolveReactionCommands(
    GameState state, {
    required int expectedRevision,
    required Map<int, GameCommand> commands,
  }) {
    final window = state.reactionWindow;
    if (window == null ||
        window.revision != expectedRevision ||
        state.revision != expectedRevision) {
      return false;
    }
    final seats =
        commands.keys
            .where((seat) => window.eligibleSeats.contains(seat))
            .toList()
          ..sort();
    for (final seat in seats) {
      final actor = state.playerAt(seat);
      if (actor == null) continue;
      for (final handler in _reactionHandlers) {
        if (handler.canReact(state, actor, window.event) &&
            handler.accepts(commands[seat]!) &&
            handler.resolve(this, state, seat, expectedRevision)) {
          return true;
        }
      }
    }
    return resolveReactionWindow(
      state,
      expectedRevision: expectedRevision,
      explodingSeats: const [],
    );
  }

  List<ReactionKind> eligibleReactions(
    GameState state,
    PlayerState actor,
    SpeechPublishedEvent event,
  ) => _reactionHandlers
      .where((handler) => handler.canReact(state, actor, event))
      .map((handler) => handler.kind)
      .toList(growable: false);

  bool explode(GameState state, int seat, {int? expectedRevision}) {
    if (expectedRevision != null && state.revision != expectedRevision) {
      return false;
    }
    if (!canExplode(state, seat)) return false;
    final wolf = state.playerAt(seat)!;
    wolf.alive = false;
    wolf.deathCause = 'explode';
    if (wolf.sheriff) {
      wolf.sheriff = false;
      _log(state, '$seat 号自爆并自动撕毁警徽。', kind: 'system');
    } else {
      _log(state, '$seat 号狼人自爆。', kind: 'system');
    }
    state.reactionWindow = null;
    state.publishedVoteResult = null;
    state.voteMap = {};
    state.pendingDeaths = [];
    state.speechOrderPlan = null;
    final winner = _calculateWinner(state);
    if (winner != null) {
      _endGame(state, winner);
    } else {
      _startNextNight(state);
    }
    _touch(state);
    return true;
  }

  void abandon(GameState state) {
    state.phase = GamePhase.abandoned;
    _log(state, '对局已由玩家主动放弃。', kind: 'system');
    _touch(state);
  }

  AiVisibleContext visibleContext(GameState state, PlayerState viewer) {
    final visibleLogs = state.logs
        .where(
          (log) =>
              log.privateToSeat == null || log.privateToSeat == viewer.seat,
        )
        .map(
          (log) => {
            'day': log.day,
            'seat': log.seat,
            'kind': log.kind,
            'text': log.text,
          },
        )
        .toList();
    final wolfTeammates = viewer.role == Role.werewolf
        ? state.players
              .where(
                (player) =>
                    player.role == Role.werewolf && player.seat != viewer.seat,
              )
              .map((player) => player.seat)
              .toList()
        : null;
    final wolfTeamProposals =
        viewer.role == Role.werewolf && state.phase == GamePhase.nightWolf
        ? <int, int?>{
            for (final entry in state.voteMap.entries)
              if (wolfTeammates!.contains(entry.key)) entry.key: entry.value,
          }
        : null;
    return AiVisibleContext(
      yourSeat: viewer.seat,
      yourRole: viewer.role.label,
      phase: state.phase,
      day: state.day,
      night: state.night,
      aliveSeats: state.alivePlayers.map((player) => player.seat).toList(),
      deadSeats: state.players
          .where((player) => !player.alive)
          .map((player) => player.seat)
          .toList(),
      candidateSeats: state.phase == GamePhase.sheriffSignup
          ? null
          : state.alivePlayers
                .where((player) => player.candidate)
                .map((player) => player.seat)
                .toList(),
      sheriffSeat: state.players
          .where((player) => player.sheriff)
          .map((player) => player.seat)
          .firstOrNull,
      speechOrder: state.speechOrderPlan?.orderedSeats,
      wolfTeammates: wolfTeammates,
      wolfTeamProposals: wolfTeamProposals,
      history: visibleLogs,
      legalTargets: currentActor(state)?.seat == viewer.seat
          ? legalTargets(state, viewer)
          : const [],
    );
  }

  CommandValidationResult _validateAiWitchCommand(
    GameState state,
    PlayerState actor,
    GameCommand command, {
    required bool hasText,
    required bool hasTarget,
  }) {
    if (hasText || !const {'heal', 'poison', 'pass'}.contains(command.choice)) {
      return const CommandValidationResult.invalid(
        '女巫 choice 只允许 heal、poison 或 pass',
      );
    }
    if (command.choice == 'pass') {
      return hasTarget
          ? const CommandValidationResult.invalid('pass 时 targetSeat 必须为 null')
          : const CommandValidationResult.valid();
    }
    if (command.choice == 'heal') {
      if (hasTarget) {
        return const CommandValidationResult.invalid(
          'heal 时 targetSeat 必须为 null',
        );
      }
      if (state.wolfTarget == null || state.witchHealUsed) {
        return const CommandValidationResult.invalid('当前不能使用解药');
      }
      if (state.wolfTarget == actor.seat && state.night > 1) {
        return const CommandValidationResult.invalid('女巫只有首夜可以自救');
      }
      return const CommandValidationResult.valid();
    }
    if (!hasTarget || state.witchPoisonUsed) {
      return const CommandValidationResult.invalid('使用毒药需要合法目标且毒药尚未使用');
    }
    return const CommandValidationResult.valid();
  }

  CommandValidationResult _validateAiLastWordsCommand(
    PlayerState actor,
    GameCommand command,
    List<int> targets, {
    required bool hasText,
    required bool hasChoice,
  }) {
    if (!hasText || hasChoice) {
      return const CommandValidationResult.invalid('遗言需要非空 text，且不允许 choice');
    }
    final canShoot = actor.role == Role.hunter && actor.deathCause != 'poison';
    if (command.targetSeat != null &&
        (!canShoot || !targets.contains(command.targetSeat))) {
      return const CommandValidationResult.invalid('当前不能选择猎人开枪目标');
    }
    return const CommandValidationResult.valid();
  }

  void _submitWitch(GameState state, PlayerState actor, GameCommand command) {
    if (command.choice == 'heal' &&
        state.wolfTarget != null &&
        !state.witchHealUsed) {
      if (state.wolfTarget == actor.seat && state.night > 1) {
        throw StateError('女巫只有首夜可以自救');
      }
      state.savedTarget = state.wolfTarget;
      state.witchHealUsed = true;
      _log(state, '你使用了解药。', kind: 'private', privateTo: actor.seat);
    } else if (command.choice == 'poison' &&
        command.targetSeat != null &&
        !state.witchPoisonUsed) {
      state.poisonTarget = command.targetSeat;
      state.witchPoisonUsed = true;
      _log(
        state,
        '你对 ${command.targetSeat} 号使用了毒药。',
        kind: 'private',
        privateTo: actor.seat,
      );
    } else {
      _log(state, '你没有使用药剂。', kind: 'private', privateTo: actor.seat);
    }
  }

  void _publishSpeech(GameState state, PlayerState actor, String text) {
    final sourcePhase = state.phase;
    final log = _log(state, text, kind: 'speech', seat: actor.seat);
    final nextRevision = state.revision + 1;
    final event = SpeechPublishedEvent(
      speakerSeat: actor.seat,
      logId: log.id,
      phase: sourcePhase,
    );
    final eligible = state.alivePlayers
        .where((player) => eligibleReactions(state, player, event).isNotEmpty)
        .map((player) => player.seat)
        .toList();
    state.reactionWindow = ReactionWindow(
      event: event,
      returnPhase: sourcePhase,
      returnCursor: state.actorCursor + 1,
      eligibleSeats: eligible,
      revision: nextRevision,
    );
    state.phase = GamePhase.postSpeechReaction;
    state.actorCursor = 0;
    state.revision = nextRevision;
    state.updatedAt = DateTime.now();
  }

  void _finishPhase(GameState state) {
    state.actorCursor = 0;
    switch (state.phase) {
      case GamePhase.roleReveal:
        state.phase = GamePhase.nightGuard;
      case GamePhase.nightGuard:
        state.lastGuardTarget = state.guardTarget;
        state.phase = GamePhase.nightWolf;
        state.voteMap = {};
      case GamePhase.nightWolf:
        state.wolfTarget = _pluralityTarget(
          state,
          state.alivePlayers.map((player) => player.seat).toList(),
        );
        final witch = state.alivePlayers
            .where((player) => player.role == Role.witch)
            .firstOrNull;
        if (witch != null) {
          _log(
            state,
            state.wolfTarget == null
                ? '狼人今晚没有形成袭击目标。'
                : '今晚被狼人袭击的是 ${state.wolfTarget} 号。',
            kind: 'private',
            privateTo: witch.seat,
          );
        }
        state.voteMap = {};
        state.phase = GamePhase.nightWitch;
      case GamePhase.nightWitch:
        state.phase = GamePhase.nightSeer;
      case GamePhase.nightSeer:
        state.phase = state.night == 1
            ? GamePhase.sheriffSignup
            : GamePhase.dawn;
      case GamePhase.sheriffSignup:
        final candidates = state.alivePlayers
            .where((player) => player.candidate)
            .map((player) => player.seat)
            .toList();
        if (candidates.isEmpty) {
          _log(state, '无人报名竞选警长，本局暂时没有警长。', kind: 'system');
          state.phase = GamePhase.dawn;
        } else {
          _log(
            state,
            '上警名单：${candidates.map((seat) => '$seat 号').join('、')}。',
            kind: 'system',
          );
          state.phase = GamePhase.sheriffCampaign;
        }
      case GamePhase.sheriffCampaign:
        state.phase = GamePhase.sheriffVote;
        state.voteMap = {};
      case GamePhase.sheriffVote:
        _publishVote(state, VoteKind.sheriff);
      case GamePhase.dayDiscussion:
        state.phase = GamePhase.dayVote;
        state.voteMap = {};
      case GamePhase.dayVote:
        _publishVote(state, VoteKind.exile);
      case GamePhase.lastWords:
        _finishLastWords(state);
      case GamePhase.badgeTransfer:
        final winner = _calculateWinner(state);
        if (winner != null) {
          _endGame(state, winner);
        } else if (_deathsCameFromNight(state)) {
          _prepareDayDiscussion(state);
        } else {
          _startNextNight(state);
        }
      case GamePhase.speechOrderChoice:
        _setRandomSpeechOrder(state);
        state.phase = GamePhase.dayDiscussion;
      case GamePhase.voteReveal:
      case GamePhase.dawn:
      case GamePhase.postSpeechReaction:
      case GamePhase.gameOver:
      case GamePhase.abandoned:
        return;
    }
    _skipEmptyActorPhases(state);
  }

  void _publishVote(GameState state, VoteKind kind) {
    final eligibleVoters = kind == VoteKind.sheriff
        ? state.alivePlayers.where((player) => !player.candidate).toList()
        : state.alivePlayers;
    final candidates = kind == VoteKind.sheriff
        ? state.alivePlayers
              .where((player) => player.candidate)
              .map((player) => player.seat)
              .toSet()
        : state.alivePlayers.map((player) => player.seat).toSet();
    final votes = <int, int?>{
      for (final voter in eligibleVoters) voter.seat: state.voteMap[voter.seat],
    };
    final tallies = <int, double>{};
    for (final entry in votes.entries) {
      if (entry.value == null || !candidates.contains(entry.value)) continue;
      final voter = state.playerAt(entry.key)!;
      final weight = kind == VoteKind.exile && voter.sheriff ? 1.5 : 1.0;
      tallies[entry.value!] = (tallies[entry.value!] ?? 0) + weight;
    }
    final maxVotes = tallies.isEmpty ? 0.0 : tallies.values.reduce(max);
    final leaders = tallies.entries
        .where((entry) => entry.value == maxVotes)
        .map((entry) => entry.key)
        .toList();
    final tied = leaders.length != 1;
    final result = PublishedVoteResult(
      kind: kind,
      votes: votes,
      tallies: tallies,
      tied: tied,
      winnerSeat: tied ? null : leaders.single,
      createdAt: DateTime.now(),
    );
    state.publishedVoteResult = result;
    state.phase = GamePhase.voteReveal;
    state.actorCursor = 0;
    final details = votes.entries
        .map(
          (entry) =>
              '${entry.key}号→${entry.value == null ? '弃票' : '${entry.value}号'}',
        )
        .join('，');
    final totals = tallies.isEmpty
        ? '无人得票'
        : tallies.entries
              .map((entry) => '${entry.key}号 ${_formatVotes(entry.value)}票')
              .join('，');
    _log(
      state,
      '${kind == VoteKind.sheriff ? '警长' : '放逐'}投票：$details。\n计票：$totals。${tied ? '结果为平票或全员弃票。' : '最高票为 ${leaders.single} 号。'}',
      kind: 'voteSummary',
    );
  }

  void _resolvePublishedVote(GameState state) {
    final result = state.publishedVoteResult;
    if (result == null) throw StateError('没有可结算的投票结果');
    state.voteMap = {};
    state.publishedVoteResult = null;
    if (result.kind == VoteKind.sheriff) {
      if (result.winnerSeat != null) {
        state.playerAt(result.winnerSeat)!.sheriff = true;
        _log(state, '${result.winnerSeat} 号当选警长。', kind: 'system');
      } else {
        _log(state, '警长投票未产生唯一最高票，本局暂时没有警长。', kind: 'system');
      }
      for (final player in state.players) {
        player.candidate = false;
      }
      state.phase = GamePhase.dawn;
      return;
    }
    if (result.winnerSeat == null) {
      _log(state, '放逐投票未产生唯一最高票，今天无人出局。', kind: 'system');
      _startNextNight(state);
      return;
    }
    final target = state.playerAt(result.winnerSeat)!;
    target.alive = false;
    target.deathCause = 'vote';
    state.pendingDeaths = [target.seat];
    _log(state, '${target.seat} 号被公投出局。', kind: 'system');
    final winner = _calculateWinner(state);
    if (winner != null) {
      _endGame(state, winner);
    } else {
      state.phase = GamePhase.lastWords;
    }
  }

  void _resolveDawn(GameState state) {
    final deaths = <int>{};
    if (state.wolfTarget != null) {
      final guarded = state.guardTarget == state.wolfTarget;
      final saved = state.savedTarget == state.wolfTarget;
      if ((!guarded && !saved) || (guarded && saved)) {
        deaths.add(state.wolfTarget!);
      }
    }
    if (state.poisonTarget != null) deaths.add(state.poisonTarget!);
    for (final seat in deaths) {
      final player = state.playerAt(seat)!;
      player.alive = false;
      player.deathCause = seat == state.poisonTarget ? 'poison' : 'night';
    }
    state.pendingDeaths = deaths.toList();
    _log(
      state,
      deaths.isEmpty
          ? '昨夜是平安夜。'
          : '昨夜死亡：${deaths.map((seat) => '$seat 号').join('、')}。',
      kind: 'system',
    );
    final winner = _calculateWinner(state);
    if (winner != null) {
      _endGame(state, winner);
    } else if (deaths.isNotEmpty) {
      state.phase = GamePhase.lastWords;
    } else {
      _prepareDayDiscussion(state);
    }
    state.actorCursor = 0;
  }

  void _finishLastWords(GameState state) {
    final deadSheriff = state.pendingDeaths.any(
      (seat) => state.playerAt(seat)?.sheriff ?? false,
    );
    final winner = _calculateWinner(state);
    if (winner != null) {
      _endGame(state, winner);
    } else if (deadSheriff) {
      state.phase = GamePhase.badgeTransfer;
    } else if (_deathsCameFromNight(state)) {
      _prepareDayDiscussion(state);
    } else {
      _startNextNight(state);
    }
  }

  void _prepareDayDiscussion(GameState state) {
    state.actorCursor = 0;
    state.speechOrderPlan = null;
    final sheriff = state.alivePlayers
        .where((player) => player.sheriff)
        .firstOrNull;
    if (sheriff == null) {
      _setRandomSpeechOrder(state);
      state.phase = GamePhase.dayDiscussion;
    } else {
      state.phase = GamePhase.speechOrderChoice;
    }
  }

  void _setSpeechOrder(
    GameState state,
    SpeechDirection direction, {
    required PlayerState sheriff,
  }) {
    final ordered = <int>[];
    for (var step = 1; step < 12; step++) {
      final seat = _wrapSeat(
        sheriff.seat + (direction == SpeechDirection.clockwise ? step : -step),
      );
      final player = state.playerAt(seat);
      if (player?.alive ?? false) ordered.add(seat);
    }
    ordered.add(sheriff.seat);
    state.speechOrderPlan = SpeechOrderPlan(
      direction: direction,
      startSeat: ordered.first,
      orderedSeats: ordered,
      sheriffSeat: sheriff.seat,
    );
    _log(
      state,
      '警长选择${direction.label}发言：从 ${ordered.first} 号开始，警长 ${sheriff.seat} 号末置位。',
      kind: 'system',
    );
  }

  void _setRandomSpeechOrder(GameState state) {
    final alive = state.alivePlayers;
    if (alive.isEmpty) return;
    final direction = _random.nextBool()
        ? SpeechDirection.clockwise
        : SpeechDirection.counterClockwise;
    final start = alive[_random.nextInt(alive.length)].seat;
    final ordered = <int>[];
    for (var step = 0; step < 12; step++) {
      final seat = _wrapSeat(
        start + (direction == SpeechDirection.clockwise ? step : -step),
      );
      if (state.playerAt(seat)?.alive ?? false) ordered.add(seat);
    }
    state.speechOrderPlan = SpeechOrderPlan(
      direction: direction,
      startSeat: start,
      orderedSeats: ordered,
    );
    _log(state, '本轮无存活警长，随机从 $start 号开始${direction.label}发言。', kind: 'system');
  }

  void _startNextNight(GameState state) {
    state.day++;
    state.night++;
    state.phase = GamePhase.nightGuard;
    state.actorCursor = 0;
    state.guardTarget = null;
    state.wolfTarget = null;
    state.savedTarget = null;
    state.poisonTarget = null;
    state.seerTarget = null;
    state.pendingDeaths = [];
    state.voteMap = {};
    state.publishedVoteResult = null;
    state.reactionWindow = null;
    state.speechOrderPlan = null;
    _log(state, '第 ${state.night} 夜开始。', kind: 'system');
    _skipEmptyActorPhases(state);
  }

  void _skipEmptyActorPhases(GameState state) {
    var guard = 0;
    const systemPhases = {
      GamePhase.dawn,
      GamePhase.voteReveal,
      GamePhase.postSpeechReaction,
      GamePhase.speechOrderChoice,
      GamePhase.gameOver,
      GamePhase.abandoned,
    };
    while (guard++ < 12 &&
        !systemPhases.contains(state.phase) &&
        actors(state).isEmpty) {
      _finishPhase(state);
    }
  }

  int? _pluralityTarget(GameState state, List<int> candidates) {
    final counts = <int, int>{};
    for (final target in state.voteMap.values) {
      if (target == null || !candidates.contains(target)) continue;
      counts[target] = (counts[target] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    final highest = counts.values.reduce(max);
    final leaders = counts.entries
        .where((entry) => entry.value == highest)
        .map((entry) => entry.key)
        .toList();
    return leaders.length == 1 ? leaders.single : null;
  }

  TeamAlignment? _calculateWinner(GameState state) {
    final wolves = state.alivePlayers
        .where((player) => player.role == Role.werewolf)
        .length;
    final villagers = state.alivePlayers
        .where((player) => player.role == Role.villager)
        .length;
    final gods = state.alivePlayers
        .where(
          (player) =>
              player.role != Role.werewolf && player.role != Role.villager,
        )
        .length;
    if (wolves == 0) return TeamAlignment.town;
    if (villagers == 0 || gods == 0) return TeamAlignment.wolves;
    return null;
  }

  void _endGame(GameState state, TeamAlignment winner) {
    state.winner = winner;
    state.phase = GamePhase.gameOver;
    state.reactionWindow = null;
    _log(
      state,
      winner == TeamAlignment.town ? '所有狼人出局，好人阵营获胜。' : '狼人完成屠边，狼人阵营获胜。',
      kind: 'system',
    );
  }

  bool _deathsCameFromNight(GameState state) => state.pendingDeaths.any((seat) {
    final cause = state.playerAt(seat)?.deathCause;
    return cause == 'night' || cause == 'poison';
  });

  int _wrapSeat(int seat) => ((seat - 1) % 12 + 12) % 12 + 1;

  String _formatVotes(double votes) => votes == votes.roundToDouble()
      ? votes.toInt().toString()
      : votes.toStringAsFixed(1);

  String _cleanSpeech(String? value, String fallback) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? fallback : text.substring(0, min(text.length, 240));
  }

  GameLog _log(
    GameState state,
    String text, {
    required String kind,
    int? seat,
    int? privateTo,
  }) {
    final log = GameLog(
      id: 'log_${DateTime.now().microsecondsSinceEpoch}_${state.logs.length}',
      text: text,
      kind: kind,
      day: state.day,
      createdAt: DateTime.now(),
      seat: seat,
      privateToSeat: privateTo,
    );
    state.logs = [...state.logs, log];
    return log;
  }

  void _touch(GameState state) {
    state.revision++;
    state.updatedAt = DateTime.now();
  }
}
