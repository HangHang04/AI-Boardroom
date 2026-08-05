import 'models.dart';

enum HumanVisiblePhase {
  roleReveal,
  night,
  sheriffSignup,
  sheriffCampaign,
  sheriffVote,
  voteReveal,
  dawn,
  speechOrderChoice,
  dayDiscussion,
  dayVote,
  postSpeechReaction,
  lastWords,
  badgeTransfer,
  gameOver,
  abandoned,
}

class PublicSeatView {
  const PublicSeatView({
    required this.seat,
    required this.name,
    required this.alive,
    required this.sheriff,
    required this.candidate,
    required this.isHuman,
    this.roleLabel,
  });

  final int seat;
  final String name;
  final bool alive;
  final bool sheriff;
  final bool candidate;
  final bool isHuman;
  final String? roleLabel;
}

class HumanActionView {
  const HumanActionView({
    required this.phase,
    required this.label,
    required this.legalTargets,
    required this.choices,
    required this.needsText,
  });

  final GamePhase phase;
  final String label;
  final List<int> legalTargets;
  final List<String> choices;
  final bool needsText;
}

class HumanGameView {
  const HumanGameView({
    required this.gameId,
    required this.title,
    required this.day,
    required this.night,
    required this.phase,
    required this.isNight,
    required this.seats,
    required this.logs,
    required this.humanSeat,
    required this.humanRole,
    required this.canExplode,
    required this.revealRoles,
    required this.automationRunning,
    required this.statusText,
    this.action,
    this.voteResult,
    this.winner,
    this.automationFailure,
  });

  final String gameId;
  final String title;
  final int day;
  final int night;
  final HumanVisiblePhase phase;
  final bool isNight;
  final List<PublicSeatView> seats;
  final List<GameLog> logs;
  final int humanSeat;
  final String humanRole;
  final bool canExplode;
  final bool revealRoles;
  final bool automationRunning;
  final String statusText;
  final HumanActionView? action;
  final PublishedVoteResult? voteResult;
  final TeamAlignment? winner;
  final String? automationFailure;
}

HumanGameView projectHumanGame({
  required GameState state,
  required PlayerState? currentActor,
  required List<int> legalTargets,
  required bool automationRunning,
  required String statusText,
  String? automationFailure,
}) {
  final revealRoles = state.phase == GamePhase.gameOver;
  final humanTurn = currentActor?.seat == state.humanSeat;
  final action = humanTurn ? _humanAction(state, legalTargets) : null;
  final safeTitle = state.isNight
      ? action == null
            ? '第 ${state.night} 夜 · 夜间行动中'
            : '第 ${state.night} 夜 · 你的行动'
      : '第 ${state.day} 天 · ${state.phase.label}';
  return HumanGameView(
    gameId: state.id,
    title: safeTitle,
    day: state.day,
    night: state.night,
    phase: _visiblePhase(state.phase),
    isNight: state.isNight,
    seats: state.players
        .map(
          (player) => PublicSeatView(
            seat: player.seat,
            name: player.name,
            alive: player.alive,
            sheriff: player.sheriff,
            candidate:
                state.phase != GamePhase.sheriffSignup && player.candidate,
            isHuman: player.isHuman,
            roleLabel: revealRoles ? player.role.label : null,
          ),
        )
        .toList(growable: false),
    logs: state.logs
        .where(
          (log) =>
              log.privateToSeat == null || log.privateToSeat == state.humanSeat,
        )
        .toList(growable: false),
    humanSeat: state.humanSeat,
    humanRole: state.human.role.label,
    canExplode:
        state.human.alive &&
        state.human.role == Role.werewolf &&
        state.isDaytime,
    revealRoles: revealRoles,
    automationRunning: automationRunning,
    statusText: statusText,
    action: action,
    voteResult: state.phase == GamePhase.voteReveal
        ? state.publishedVoteResult
        : null,
    winner: state.winner,
    automationFailure: automationFailure,
  );
}

HumanActionView _humanAction(GameState state, List<int> legalTargets) {
  return switch (state.phase) {
    GamePhase.roleReveal => const HumanActionView(
      phase: GamePhase.roleReveal,
      label: '确认你的身份',
      legalTargets: [],
      choices: ['confirm'],
      needsText: false,
    ),
    GamePhase.nightGuard => HumanActionView(
      phase: state.phase,
      label: '选择今晚的守护目标',
      legalTargets: legalTargets,
      choices: const ['protect', 'pass'],
      needsText: false,
    ),
    GamePhase.nightWolf => HumanActionView(
      phase: state.phase,
      label: '提交狼人袭击目标',
      legalTargets: legalTargets,
      choices: const ['attack', 'pass'],
      needsText: false,
    ),
    GamePhase.nightWitch => HumanActionView(
      phase: state.phase,
      label: '决定是否使用药剂',
      legalTargets: legalTargets,
      choices: const ['heal', 'poison', 'pass'],
      needsText: false,
    ),
    GamePhase.nightSeer => HumanActionView(
      phase: state.phase,
      label: '选择今晚的查验目标',
      legalTargets: legalTargets,
      choices: const ['inspect', 'pass'],
      needsText: false,
    ),
    GamePhase.sheriffSignup => const HumanActionView(
      phase: GamePhase.sheriffSignup,
      label: '是否报名竞选警长？',
      legalTargets: [],
      choices: ['candidate', 'skip'],
      needsText: false,
    ),
    GamePhase.sheriffCampaign => const HumanActionView(
      phase: GamePhase.sheriffCampaign,
      label: '发表竞选发言',
      legalTargets: [],
      choices: ['speak'],
      needsText: true,
    ),
    GamePhase.sheriffVote => HumanActionView(
      phase: state.phase,
      label: '投出警长票',
      legalTargets: legalTargets,
      choices: const ['vote', 'pass'],
      needsText: false,
    ),
    GamePhase.speechOrderChoice => const HumanActionView(
      phase: GamePhase.speechOrderChoice,
      label: '选择今天的发言方向',
      legalTargets: [],
      choices: ['clockwise', 'counterClockwise'],
      needsText: false,
    ),
    GamePhase.dayDiscussion => const HumanActionView(
      phase: GamePhase.dayDiscussion,
      label: '轮到你公开发言',
      legalTargets: [],
      choices: ['speak'],
      needsText: true,
    ),
    GamePhase.dayVote => HumanActionView(
      phase: state.phase,
      label: '提交放逐投票',
      legalTargets: legalTargets,
      choices: const ['vote', 'pass'],
      needsText: false,
    ),
    GamePhase.lastWords => HumanActionView(
      phase: state.phase,
      label: '发表离场遗言',
      legalTargets: legalTargets,
      choices: const ['speak', 'pass'],
      needsText: true,
    ),
    GamePhase.badgeTransfer => HumanActionView(
      phase: state.phase,
      label: '移交或撕毁警徽',
      legalTargets: legalTargets,
      choices: const ['transfer', 'tear'],
      needsText: false,
    ),
    _ => HumanActionView(
      phase: state.phase,
      label: '完成你的行动',
      legalTargets: legalTargets,
      choices: const ['pass'],
      needsText: false,
    ),
  };
}

HumanVisiblePhase _visiblePhase(GamePhase phase) => switch (phase) {
  GamePhase.roleReveal => HumanVisiblePhase.roleReveal,
  GamePhase.nightGuard ||
  GamePhase.nightWolf ||
  GamePhase.nightWitch ||
  GamePhase.nightSeer => HumanVisiblePhase.night,
  GamePhase.sheriffSignup => HumanVisiblePhase.sheriffSignup,
  GamePhase.sheriffCampaign => HumanVisiblePhase.sheriffCampaign,
  GamePhase.sheriffVote => HumanVisiblePhase.sheriffVote,
  GamePhase.voteReveal => HumanVisiblePhase.voteReveal,
  GamePhase.dawn => HumanVisiblePhase.dawn,
  GamePhase.speechOrderChoice => HumanVisiblePhase.speechOrderChoice,
  GamePhase.dayDiscussion => HumanVisiblePhase.dayDiscussion,
  GamePhase.dayVote => HumanVisiblePhase.dayVote,
  GamePhase.postSpeechReaction => HumanVisiblePhase.postSpeechReaction,
  GamePhase.lastWords => HumanVisiblePhase.lastWords,
  GamePhase.badgeTransfer => HumanVisiblePhase.badgeTransfer,
  GamePhase.gameOver => HumanVisiblePhase.gameOver,
  GamePhase.abandoned => HumanVisiblePhase.abandoned,
};
