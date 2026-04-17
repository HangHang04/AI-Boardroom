import { roleAlignmentMap, type ChatMessage, type PrivateLogEntry, type PrivatePlayerView, type PublicGameView } from "@boardroom/shared";
import { getPlayer } from "./helpers";
import { getAllowedActions } from "./engine";
import type { GameEvent, GameState } from "./types";

function wolfMatesForSeat(state: GameState, seat: number): number[] {
  const player = getPlayer(state, seat);

  if (roleAlignmentMap[player.role] !== "wolf" || !player.joinedWolfPack) {
    return [];
  }

  return state.players
    .filter((candidate) => candidate.seat !== seat && candidate.joinedWolfPack)
    .map((candidate) => candidate.seat);
}

export function projectPublicGame(state: GameState, phaseEndsAt: number | null): PublicGameView {
  return {
    phase: state.phase,
    day: state.day,
    night: state.night,
    sheriffSeat: state.sheriffSeat,
    winner: state.winner,
    phaseEndsAt,
    players: state.players.map((player) => ({
      seat: player.seat,
      displayName: player.displayName,
      alive: player.alive,
      connected: player.connected,
      sheriff: player.sheriff,
      eliminatedAtPhase: player.eliminatedAtPhase
    })),
    recentEvents: state.publicEvents.slice(-10).map((item) => ({
      id: item.id,
      createdAt: item.createdAt,
      text: item.text
    }))
  };
}

export function projectPrivateView(state: GameState, seat: number): PrivatePlayerView {
  const player = getPlayer(state, seat);
  const privateLog = [...(state.privateEvents[seat] ?? []), ...state.publicEvents]
    .sort((left, right) => left.createdAt - right.createdAt)
    .slice(-16)
    .map<PrivateLogEntry>((item) => ({
      id: item.id,
      createdAt: item.createdAt,
      text: item.text
    }));

  return {
    seat,
    displayName: player.displayName,
    role: player.role,
    alignment: roleAlignmentMap[player.role],
    alive: player.alive,
    joinedWolfPack: player.joinedWolfPack,
    mimickedRole: player.mimic?.visibleRole ?? null,
    privateLog,
    allowedActions: getAllowedActions(state, seat),
    wolfMates: wolfMatesForSeat(state, seat)
  };
}

export function toSystemMessages(events: GameEvent[]): ChatMessage[] {
  return events.map((item) => ({
    id: item.id,
    channel: item.scope === "public" ? "system" : "private",
    text: item.text,
    createdAt: item.createdAt,
    authorName: "系统",
    seat: null,
    recipientSeat: item.scope === "private" ? item.recipientSeat : null
  }));
}

