import 'dart:convert';

enum Role { werewolf, villager, seer, witch, hunter, guard }

enum TeamAlignment { town, wolves }

enum GamePhase {
  roleReveal,
  nightGuard,
  nightWolf,
  nightWitch,
  nightSeer,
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

enum SpeechDirection { clockwise, counterClockwise }

enum VoteKind { sheriff, exile }

enum ReactionKind { wolfExplode }

extension RoleLabels on Role {
  String get label => switch (this) {
    Role.werewolf => '狼人',
    Role.villager => '平民',
    Role.seer => '预言家',
    Role.witch => '女巫',
    Role.hunter => '猎人',
    Role.guard => '守卫',
  };

  TeamAlignment get alignment =>
      this == Role.werewolf ? TeamAlignment.wolves : TeamAlignment.town;
}

extension PhaseLabels on GamePhase {
  String get label => switch (this) {
    GamePhase.roleReveal => '身份确认',
    GamePhase.nightGuard ||
    GamePhase.nightWolf ||
    GamePhase.nightWitch ||
    GamePhase.nightSeer => '夜间行动',
    GamePhase.sheriffSignup => '上警报名',
    GamePhase.sheriffCampaign => '竞选发言',
    GamePhase.sheriffVote => '警长投票',
    GamePhase.voteReveal => '投票公示',
    GamePhase.dawn => '天亮公布',
    GamePhase.speechOrderChoice => '选择发言顺序',
    GamePhase.dayDiscussion => '白天讨论',
    GamePhase.dayVote => '放逐投票',
    GamePhase.postSpeechReaction => '发言反应',
    GamePhase.lastWords => '离场遗言',
    GamePhase.badgeTransfer => '警徽处理',
    GamePhase.gameOver => '对局结束',
    GamePhase.abandoned => '对局已放弃',
  };
}

extension SpeechDirectionLabels on SpeechDirection {
  String get label => this == SpeechDirection.clockwise ? '顺时针' : '逆时针';
}

class ApiProfile {
  const ApiProfile({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.model,
    this.temperature = 0.8,
    this.timeoutSeconds = 45,
    this.allowInsecureHttp = false,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String model;
  final double temperature;
  final int timeoutSeconds;
  final bool allowInsecureHttp;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'model': model,
    'temperature': temperature,
    'timeoutSeconds': timeoutSeconds,
    'allowInsecureHttp': allowInsecureHttp,
  };

  factory ApiProfile.fromJson(Map<String, Object?> json) => ApiProfile(
    id: json['id']! as String,
    name: json['name']! as String,
    baseUrl: json['baseUrl']! as String,
    model: json['model']! as String,
    temperature: (json['temperature'] as num?)?.toDouble() ?? 0.8,
    timeoutSeconds: (json['timeoutSeconds'] as num?)?.toInt() ?? 45,
    allowInsecureHttp: json['allowInsecureHttp'] as bool? ?? false,
  );
}

class PlayerState {
  PlayerState({
    required this.seat,
    required this.name,
    required this.role,
    required this.isHuman,
    required this.personality,
    this.profileId,
    this.alive = true,
    this.sheriff = false,
    this.candidate = false,
    this.deathCause,
  });

  final int seat;
  final String name;
  final Role role;
  final bool isHuman;
  final String personality;
  String? profileId;
  bool alive;
  bool sheriff;
  bool candidate;
  String? deathCause;

  Map<String, Object?> toJson() => {
    'seat': seat,
    'name': name,
    'role': role.name,
    'isHuman': isHuman,
    'personality': personality,
    'profileId': profileId,
    'alive': alive,
    'sheriff': sheriff,
    'candidate': candidate,
    'deathCause': deathCause,
  };

  factory PlayerState.fromJson(Map<String, Object?> json) => PlayerState(
    seat: (json['seat'] as num).toInt(),
    name: json['name']! as String,
    role: Role.values.byName(json['role']! as String),
    isHuman: json['isHuman']! as bool,
    personality: json['personality']! as String,
    profileId: json['profileId'] as String?,
    alive: json['alive'] as bool? ?? true,
    sheriff: json['sheriff'] as bool? ?? false,
    candidate: json['candidate'] as bool? ?? false,
    deathCause: json['deathCause'] as String?,
  );
}

class GameLog {
  const GameLog({
    required this.id,
    required this.text,
    required this.kind,
    required this.day,
    required this.createdAt,
    this.seat,
    this.privateToSeat,
  });

  final String id;
  final String text;
  final String kind;
  final int day;
  final DateTime createdAt;
  final int? seat;
  final int? privateToSeat;

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'kind': kind,
    'day': day,
    'createdAt': createdAt.toIso8601String(),
    'seat': seat,
    'privateToSeat': privateToSeat,
  };

  factory GameLog.fromJson(Map<String, Object?> json) => GameLog(
    id: json['id']! as String,
    text: json['text']! as String,
    kind: json['kind']! as String,
    day: (json['day'] as num).toInt(),
    createdAt: DateTime.parse(json['createdAt']! as String),
    seat: (json['seat'] as num?)?.toInt(),
    privateToSeat: (json['privateToSeat'] as num?)?.toInt(),
  );
}

class SpeechOrderPlan {
  const SpeechOrderPlan({
    required this.direction,
    required this.startSeat,
    required this.orderedSeats,
    this.sheriffSeat,
  });

  final SpeechDirection direction;
  final int startSeat;
  final List<int> orderedSeats;
  final int? sheriffSeat;

  Map<String, Object?> toJson() => {
    'direction': direction.name,
    'startSeat': startSeat,
    'orderedSeats': orderedSeats,
    'sheriffSeat': sheriffSeat,
  };

  factory SpeechOrderPlan.fromJson(Map<String, Object?> json) =>
      SpeechOrderPlan(
        direction: SpeechDirection.values.byName(json['direction']! as String),
        startSeat: (json['startSeat'] as num).toInt(),
        orderedSeats: (json['orderedSeats']! as List)
            .map((value) => (value as num).toInt())
            .toList(),
        sheriffSeat: (json['sheriffSeat'] as num?)?.toInt(),
      );
}

class SpeechPublishedEvent {
  const SpeechPublishedEvent({
    required this.speakerSeat,
    required this.logId,
    required this.phase,
  });

  final int speakerSeat;
  final String logId;
  final GamePhase phase;

  Map<String, Object?> toJson() => {
    'speakerSeat': speakerSeat,
    'logId': logId,
    'phase': phase.name,
  };

  factory SpeechPublishedEvent.fromJson(Map<String, Object?> json) =>
      SpeechPublishedEvent(
        speakerSeat: (json['speakerSeat'] as num).toInt(),
        logId: json['logId']! as String,
        phase: GamePhase.values.byName(json['phase']! as String),
      );
}

class ReactionWindow {
  const ReactionWindow({
    required this.event,
    required this.returnPhase,
    required this.returnCursor,
    required this.eligibleSeats,
    required this.revision,
  });

  final SpeechPublishedEvent event;
  final GamePhase returnPhase;
  final int returnCursor;
  final List<int> eligibleSeats;
  final int revision;

  Map<String, Object?> toJson() => {
    'event': event.toJson(),
    'returnPhase': returnPhase.name,
    'returnCursor': returnCursor,
    'eligibleSeats': eligibleSeats,
    'revision': revision,
  };

  factory ReactionWindow.fromJson(Map<String, Object?> json) => ReactionWindow(
    event: SpeechPublishedEvent.fromJson(
      Map<String, Object?>.from(json['event']! as Map),
    ),
    returnPhase: GamePhase.values.byName(json['returnPhase']! as String),
    returnCursor: (json['returnCursor'] as num).toInt(),
    eligibleSeats: (json['eligibleSeats']! as List)
        .map((value) => (value as num).toInt())
        .toList(),
    revision: (json['revision'] as num).toInt(),
  );
}

class PublishedVoteResult {
  const PublishedVoteResult({
    required this.kind,
    required this.votes,
    required this.tallies,
    required this.tied,
    required this.createdAt,
    this.winnerSeat,
  });

  final VoteKind kind;
  final Map<int, int?> votes;
  final Map<int, double> tallies;
  final bool tied;
  final int? winnerSeat;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'votes': votes.map((key, value) => MapEntry('$key', value)),
    'tallies': tallies.map((key, value) => MapEntry('$key', value)),
    'tied': tied,
    'winnerSeat': winnerSeat,
    'createdAt': createdAt.toIso8601String(),
  };

  factory PublishedVoteResult.fromJson(Map<String, Object?> json) =>
      PublishedVoteResult(
        kind: VoteKind.values.byName(json['kind']! as String),
        votes: (json['votes']! as Map).map(
          (key, value) => MapEntry(int.parse('$key'), (value as num?)?.toInt()),
        ),
        tallies: (json['tallies']! as Map).map(
          (key, value) =>
              MapEntry(int.parse('$key'), (value as num).toDouble()),
        ),
        tied: json['tied']! as bool,
        winnerSeat: (json['winnerSeat'] as num?)?.toInt(),
        createdAt: DateTime.parse(json['createdAt']! as String),
      );
}

class GameState {
  GameState({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.players,
    required this.humanSeat,
    required this.phase,
    required this.logs,
    this.schemaVersion = 2,
    this.revision = 0,
    this.day = 1,
    this.night = 1,
    this.actorCursor = 0,
    this.guardTarget,
    this.lastGuardTarget,
    this.wolfTarget,
    this.savedTarget,
    this.poisonTarget,
    this.seerTarget,
    List<int> pendingDeaths = const [],
    Map<int, int?> voteMap = const {},
    this.witchHealUsed = false,
    this.witchPoisonUsed = false,
    this.speechOrderPlan,
    this.reactionWindow,
    this.publishedVoteResult,
    this.winner,
  }) : pendingDeaths = List<int>.of(pendingDeaths),
       voteMap = Map<int, int?>.of(voteMap);

  final String id;
  final DateTime createdAt;
  final int schemaVersion;
  DateTime updatedAt;
  final List<PlayerState> players;
  final int humanSeat;
  GamePhase phase;
  List<GameLog> logs;
  int revision;
  int day;
  int night;
  int actorCursor;
  int? guardTarget;
  int? lastGuardTarget;
  int? wolfTarget;
  int? savedTarget;
  int? poisonTarget;
  int? seerTarget;
  List<int> pendingDeaths;
  Map<int, int?> voteMap;
  bool witchHealUsed;
  bool witchPoisonUsed;
  SpeechOrderPlan? speechOrderPlan;
  ReactionWindow? reactionWindow;
  PublishedVoteResult? publishedVoteResult;
  TeamAlignment? winner;

  PlayerState get human =>
      players.firstWhere((player) => player.seat == humanSeat);
  List<PlayerState> get alivePlayers =>
      players.where((player) => player.alive).toList();
  PlayerState? playerAt(int? seat) => seat == null
      ? null
      : players.where((player) => player.seat == seat).firstOrNull;

  bool get isNight => const {
    GamePhase.nightGuard,
    GamePhase.nightWolf,
    GamePhase.nightWitch,
    GamePhase.nightSeer,
  }.contains(phase);

  bool get isDaytime => const {
    GamePhase.sheriffSignup,
    GamePhase.sheriffCampaign,
    GamePhase.sheriffVote,
    GamePhase.voteReveal,
    GamePhase.dawn,
    GamePhase.speechOrderChoice,
    GamePhase.dayDiscussion,
    GamePhase.dayVote,
    GamePhase.postSpeechReaction,
    GamePhase.lastWords,
    GamePhase.badgeTransfer,
  }.contains(phase);

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'players': players.map((player) => player.toJson()).toList(),
    'humanSeat': humanSeat,
    'phase': phase.name,
    'logs': logs.map((log) => log.toJson()).toList(),
    'revision': revision,
    'day': day,
    'night': night,
    'actorCursor': actorCursor,
    'guardTarget': guardTarget,
    'lastGuardTarget': lastGuardTarget,
    'wolfTarget': wolfTarget,
    'savedTarget': savedTarget,
    'poisonTarget': poisonTarget,
    'seerTarget': seerTarget,
    'pendingDeaths': pendingDeaths,
    'voteMap': voteMap.map((key, value) => MapEntry('$key', value)),
    'witchHealUsed': witchHealUsed,
    'witchPoisonUsed': witchPoisonUsed,
    'speechOrderPlan': speechOrderPlan?.toJson(),
    'reactionWindow': reactionWindow?.toJson(),
    'publishedVoteResult': publishedVoteResult?.toJson(),
    'winner': winner?.name,
  };

  String encode() => jsonEncode(toJson());

  factory GameState.decode(String source) {
    final json = jsonDecode(source) as Map<String, Object?>;
    final version = (json['schemaVersion'] as num?)?.toInt() ?? 1;
    final players = (json['players']! as List)
        .map(
          (item) =>
              PlayerState.fromJson(Map<String, Object?>.from(item as Map)),
        )
        .toList();
    var phase = GamePhase.values.byName(json['phase']! as String);
    var actorCursor = (json['actorCursor'] as num).toInt();
    if (version == 1 && phase == GamePhase.sheriffCampaign) {
      phase = GamePhase.sheriffSignup;
      actorCursor = 0;
      for (final player in players) {
        player.candidate = false;
      }
    }
    return GameState(
      id: json['id']! as String,
      createdAt: DateTime.parse(json['createdAt']! as String),
      updatedAt: DateTime.parse(json['updatedAt']! as String),
      players: players,
      humanSeat: (json['humanSeat'] as num).toInt(),
      phase: phase,
      logs: (json['logs']! as List)
          .map(
            (item) => GameLog.fromJson(Map<String, Object?>.from(item as Map)),
          )
          .toList(),
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      day: (json['day'] as num).toInt(),
      night: (json['night'] as num).toInt(),
      actorCursor: actorCursor,
      guardTarget: (json['guardTarget'] as num?)?.toInt(),
      lastGuardTarget: (json['lastGuardTarget'] as num?)?.toInt(),
      wolfTarget: (json['wolfTarget'] as num?)?.toInt(),
      savedTarget: (json['savedTarget'] as num?)?.toInt(),
      poisonTarget: (json['poisonTarget'] as num?)?.toInt(),
      seerTarget: (json['seerTarget'] as num?)?.toInt(),
      pendingDeaths: (json['pendingDeaths'] as List? ?? [])
          .map((value) => (value as num).toInt())
          .toList(),
      voteMap: (json['voteMap'] as Map? ?? {}).map(
        (key, value) => MapEntry(int.parse('$key'), (value as num?)?.toInt()),
      ),
      witchHealUsed: json['witchHealUsed'] as bool? ?? false,
      witchPoisonUsed: json['witchPoisonUsed'] as bool? ?? false,
      speechOrderPlan: json['speechOrderPlan'] == null
          ? null
          : SpeechOrderPlan.fromJson(
              Map<String, Object?>.from(json['speechOrderPlan']! as Map),
            ),
      reactionWindow: json['reactionWindow'] == null
          ? null
          : ReactionWindow.fromJson(
              Map<String, Object?>.from(json['reactionWindow']! as Map),
            ),
      publishedVoteResult: json['publishedVoteResult'] == null
          ? null
          : PublishedVoteResult.fromJson(
              Map<String, Object?>.from(json['publishedVoteResult']! as Map),
            ),
      winner: json['winner'] == null
          ? null
          : TeamAlignment.values.byName(json['winner']! as String),
    );
  }
}

extension FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
