import type {
  ActionKind,
  Alignment,
  ChatMessage,
  GamePhase,
  RoleId,
  RulesConfig,
  SeatKind
} from "@boardroom/shared";

export interface GameSeatInput {
  seat: number;
  playerId: string;
  displayName: string;
  kind: SeatKind;
}

export interface GameEvent {
  id: string;
  createdAt: number;
  text: string;
  scope: "public" | "private";
  recipientSeat: number | null;
}

export interface MimicState {
  targetSeat: number;
  visibleRole: RoleId;
  inheritedRole: RoleId;
  activatedNight: number;
}

export interface GamePlayerState {
  seat: number;
  playerId: string;
  displayName: string;
  kind: SeatKind;
  role: RoleId;
  alive: boolean;
  connected: boolean;
  sheriff: boolean;
  joinedWolfPack: boolean;
  eliminatedAtPhase: GamePhase | null;
  mimic: MimicState | null;
  usedAbilities: {
    witchHeal: boolean;
    witchPoison: boolean;
    hunterShot: boolean;
    hiddenMimic: boolean;
  };
  lastGuardedSeat: number | null;
}

export interface NightState {
  wolfVotes: Record<number, number | null>;
  hiddenMimicTargets: Record<number, number | null>;
  guardTargets: Record<number, number | null>;
  mirrorTargets: Record<number, number | null>;
  witchBrews: Record<number, { saveTarget: boolean; poisonTarget: number | null }>;
}

export interface GameState {
  phase: GamePhase;
  day: number;
  night: number;
  config: RulesConfig;
  players: GamePlayerState[];
  sheriffSeat: number | null;
  publicEvents: GameEvent[];
  privateEvents: Record<number, GameEvent[]>;
  sheriffVotes: Record<number, number | null>;
  dayVotes: Record<number, number | null>;
  nightState: NightState;
  pendingHunterShots: number[];
  winner: Alignment | null;
}

export interface TransitionResult {
  state: GameState;
  events: GameEvent[];
}

export interface ResolvedDeath {
  seat: number;
  source: "night" | "vote" | "shot" | "poison";
}

export type NightActionKind =
  | Extract<ActionKind, "wolf_kill" | "hidden_mimic" | "mirror_inspect" | "guard_protect" | "witch_brew">
  | "none";

export type SystemMessageFactory = (events: GameEvent[]) => ChatMessage[];

