import { roleAlignmentMap, roleDisplayMap, type RoleId } from "@boardroom/shared";
import type { GameEvent, GamePlayerState, GameState, NightState } from "./types";

export const roleDeck: RoleId[] = [
  "villager",
  "villager",
  "villager",
  "villager",
  "werewolf",
  "werewolf",
  "werewolf",
  "awakened_hidden_wolf",
  "mirror_girl",
  "witch",
  "guard",
  "hunter"
];

export function makeId(prefix: string): string {
  return `${prefix}_${Math.random().toString(36).slice(2, 10)}`;
}

export function createEvent(
  text: string,
  scope: "public" | "private",
  recipientSeat: number | null = null
): GameEvent {
  return {
    id: makeId(scope),
    createdAt: Date.now(),
    text,
    scope,
    recipientSeat
  };
}

export function shuffle<T>(items: T[], rng: () => number): T[] {
  const copy = [...items];

  for (let index = copy.length - 1; index > 0; index -= 1) {
    const target = Math.floor(rng() * (index + 1));
    [copy[index], copy[target]] = [copy[target] as T, copy[index] as T];
  }

  return copy;
}

export function emptyNightState(): NightState {
  return {
    wolfVotes: {},
    hiddenMimicTargets: {},
    guardTargets: {},
    mirrorTargets: {},
    witchBrews: {}
  };
}

export function getPlayer(state: GameState, seat: number): GamePlayerState {
  const player = state.players.find((item) => item.seat === seat);

  if (!player) {
    throw new Error(`Seat ${seat} not found`);
  }

  return player;
}

export function isAliveSeat(state: GameState, seat: number | null): seat is number {
  return typeof seat === "number" && state.players.some((player) => player.seat === seat && player.alive);
}

export function getInspectionRole(player: GamePlayerState): RoleId {
  if (player.role === "awakened_hidden_wolf" && player.mimic) {
    return player.mimic.visibleRole;
  }

  return player.role;
}

export function getEffectiveAbilityRole(player: GamePlayerState, currentNight: number): RoleId {
  if (
    player.role === "awakened_hidden_wolf" &&
    player.mimic &&
    player.mimic.activatedNight <= currentNight
  ) {
    return player.mimic.inheritedRole;
  }

  return player.role;
}

export function canUseHunterShot(player: GamePlayerState, currentNight: number): boolean {
  return getEffectiveAbilityRole(player, currentNight) === "hunter" && !player.usedAbilities.hunterShot;
}

export function getWolfSeats(state: GameState): number[] {
  return state.players
    .filter((player) => player.alive && (player.role === "werewolf" || (player.role === "awakened_hidden_wolf" && player.joinedWolfPack)))
    .map((player) => player.seat);
}

export function allAliveHaveVoted(state: GameState, votes: Record<number, number | null>): boolean {
  return state.players.filter((player) => player.alive).every((player) => Object.prototype.hasOwnProperty.call(votes, player.seat));
}

export function allNightActorsSubmitted(state: GameState, getAllowedNightActions: (state: GameState, seat: number) => string[]): boolean {
  const alivePlayers = state.players.filter((player) => player.alive);

  for (const player of alivePlayers) {
    const actions = getAllowedNightActions(state, player.seat);
    for (const action of actions) {
      if (action === "wolf_kill" && !Object.prototype.hasOwnProperty.call(state.nightState.wolfVotes, player.seat)) {
        return false;
      }
      if (action === "hidden_mimic" && !Object.prototype.hasOwnProperty.call(state.nightState.hiddenMimicTargets, player.seat)) {
        return false;
      }
      if (action === "guard_protect" && !Object.prototype.hasOwnProperty.call(state.nightState.guardTargets, player.seat)) {
        return false;
      }
      if (action === "mirror_inspect" && !Object.prototype.hasOwnProperty.call(state.nightState.mirrorTargets, player.seat)) {
        return false;
      }
      if (action === "witch_brew" && !Object.prototype.hasOwnProperty.call(state.nightState.witchBrews, player.seat)) {
        return false;
      }
    }
  }

  return true;
}

export function appendEvents(state: GameState, events: GameEvent[]): void {
  for (const nextEvent of events) {
    if (nextEvent.scope === "public") {
      state.publicEvents.push(nextEvent);
      continue;
    }

    if (nextEvent.recipientSeat != null) {
      state.privateEvents[nextEvent.recipientSeat] ??= [];
      state.privateEvents[nextEvent.recipientSeat]?.push(nextEvent);
    }
  }
}

export function resolvePlurality(votes: Record<number, number | null>): number | null {
  const tally = new Map<number, number>();

  for (const seat of Object.values(votes)) {
    if (seat == null) {
      continue;
    }
    tally.set(seat, (tally.get(seat) ?? 0) + 1);
  }

  if (tally.size === 0) {
    return null;
  }

  const ranked = [...tally.entries()].sort((left, right) => right[1] - left[1]);
  const [winnerSeat, winnerVotes] = ranked[0] as [number, number];
  const nextVotes = ranked[1]?.[1] ?? -1;
  return winnerVotes > nextVotes ? winnerSeat : null;
}

export function calculateWinner(state: GameState): "town" | "wolf" | null {
  const wolvesAlive = state.players.filter((player) => player.alive && roleAlignmentMap[player.role] === "wolf").length;
  const townAlive = state.players.filter((player) => player.alive && roleAlignmentMap[player.role] === "town").length;

  if (wolvesAlive === 0) {
    return "town";
  }

  if (wolvesAlive >= townAlive) {
    return "wolf";
  }

  return null;
}

export function roleText(role: RoleId): string {
  return roleDisplayMap[role];
}
