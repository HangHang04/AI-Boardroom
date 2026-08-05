import '../game/models.dart';

class AiVisibleContext {
  const AiVisibleContext({
    required this.yourSeat,
    required this.yourRole,
    required this.phase,
    required this.day,
    required this.night,
    required this.aliveSeats,
    required this.deadSeats,
    required this.sheriffSeat,
    required this.history,
    required this.legalTargets,
    this.candidateSeats,
    this.speechOrder,
    this.wolfTeammates,
    this.wolfTeamProposals,
  });

  final int yourSeat;
  final String yourRole;
  final GamePhase phase;
  final int day;
  final int night;
  final List<int> aliveSeats;
  final List<int> deadSeats;
  final List<int>? candidateSeats;
  final int? sheriffSeat;
  final List<int>? speechOrder;
  final List<int>? wolfTeammates;
  final Map<int, int?>? wolfTeamProposals;
  final List<Map<String, Object?>> history;
  final List<int> legalTargets;

  Map<String, Object?> toJson() => {
    'yourSeat': yourSeat,
    'yourRole': yourRole,
    'phase': phase.label,
    'day': day,
    'night': night,
    'aliveSeats': aliveSeats,
    'deadSeats': deadSeats,
    if (candidateSeats != null) 'candidateSeats': candidateSeats,
    'sheriffSeat': sheriffSeat,
    if (speechOrder != null) 'speechOrder': speechOrder,
    if (wolfTeammates != null) 'wolfTeammates': wolfTeammates,
    if (wolfTeamProposals != null)
      'wolfTeamProposals': wolfTeamProposals!.map(
        (seat, target) => MapEntry('$seat', target),
      ),
    'history': history,
    'legalTargets': legalTargets,
  };
}

class AiDecisionRequest {
  const AiDecisionRequest({
    required this.actorSeat,
    required this.actorPersonality,
    required this.phase,
    required this.visibleContext,
    this.correction,
  });

  final int actorSeat;
  final String actorPersonality;
  final GamePhase phase;
  final AiVisibleContext visibleContext;
  final String? correction;

  AiDecisionRequest withCorrection(String value) => AiDecisionRequest(
    actorSeat: actorSeat,
    actorPersonality: actorPersonality,
    phase: phase,
    visibleContext: visibleContext,
    correction: value,
  );
}

enum AiDecisionStatus { accepted, repaired, fallback }

class AiDecisionDiagnostic {
  const AiDecisionDiagnostic({
    required this.seat,
    required this.phase,
    required this.profileName,
    required this.model,
    required this.status,
    this.reason,
  });

  final int seat;
  final GamePhase phase;
  final String profileName;
  final String model;
  final AiDecisionStatus status;
  final String? reason;

  @override
  String toString() {
    final detail = reason == null ? '' : ' reason=$reason';
    return 'seat=$seat phase=${phase.name} profile=$profileName '
        'model=$model status=${status.name}$detail';
  }
}
