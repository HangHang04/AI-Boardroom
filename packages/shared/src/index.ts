import { z } from "zod";

export const MAX_PLAYERS = 12;
export const ROOM_CODE_LENGTH = 6;

export const roleIds = [
  "villager",
  "werewolf",
  "awakened_hidden_wolf",
  "mirror_girl",
  "witch",
  "guard",
  "hunter"
] as const;

export const seatKinds = ["human", "ai_reserved"] as const;
export const roomStatuses = ["lobby", "in_game", "finished"] as const;
export const gamePhases = [
  "Lobby",
  "SheriffElection",
  "NightAction",
  "DayDiscussion",
  "DayVote",
  "ResolveDeaths",
  "GameOver"
] as const;
export const alignments = ["town", "wolf"] as const;

export type RoleId = (typeof roleIds)[number];
export type SeatKind = (typeof seatKinds)[number];
export type RoomStatus = (typeof roomStatuses)[number];
export type GamePhase = (typeof gamePhases)[number];
export type Alignment = (typeof alignments)[number];

export type ActionKind =
  | "sheriff_vote"
  | "wolf_kill"
  | "hidden_mimic"
  | "mirror_inspect"
  | "guard_protect"
  | "witch_brew"
  | "day_vote"
  | "hunter_shot";

export interface RulesConfig {
  discussionSeconds: number;
  voteSeconds: number;
  nightSeconds: number;
  deadCanSpeak: boolean;
  witchCanSelfSaveFirstNight: boolean;
}

export interface SeatSnapshot {
  seat: number;
  kind: SeatKind;
  occupied: boolean;
  playerId: string | null;
  displayName: string | null;
  connected: boolean;
  ready: boolean;
  isHost: boolean;
  locked: boolean;
}

export interface PublicPlayerState {
  seat: number;
  displayName: string;
  alive: boolean;
  connected: boolean;
  sheriff: boolean;
  eliminatedAtPhase: GamePhase | null;
}

export interface ChatMessage {
  id: string;
  channel: "public" | "system" | "private";
  text: string;
  createdAt: number;
  authorName: string;
  seat: number | null;
  recipientSeat: number | null;
}

export interface AllowedAction {
  kind: ActionKind;
  label: string;
  minTargets: number;
  maxTargets: number;
  canSkip?: boolean;
}

export interface PrivateLogEntry {
  id: string;
  createdAt: number;
  text: string;
}

export interface PublicGameView {
  phase: GamePhase;
  day: number;
  night: number;
  sheriffSeat: number | null;
  winner: Alignment | null;
  phaseEndsAt: number | null;
  players: PublicPlayerState[];
  recentEvents: PrivateLogEntry[];
}

export interface PrivatePlayerView {
  seat: number;
  displayName: string;
  role: RoleId | null;
  alignment: Alignment | null;
  alive: boolean;
  joinedWolfPack: boolean;
  mimickedRole: RoleId | null;
  privateLog: PrivateLogEntry[];
  allowedActions: AllowedAction[];
  wolfMates: number[];
}

export interface RoomSnapshot {
  roomCode: string;
  status: RoomStatus;
  hostSeat: number | null;
  seats: SeatSnapshot[];
  config: RulesConfig;
  publicGame: PublicGameView | null;
  privateView: PrivatePlayerView | null;
  visibleMessages: ChatMessage[];
  you: {
    playerId: string;
    seat: number | null;
    isHost: boolean;
  } | null;
}

export interface CreateRoomInput {
  nickname: string;
}

export interface JoinRoomInput {
  nickname: string;
}

export interface UpdateRulesInput {
  playerId: string;
  config: RulesConfig;
}

export interface StartRoomInput {
  playerId: string;
}

export interface ToggleSeatKindInput {
  playerId: string;
  seat: number;
  kind: SeatKind;
}

export type GameActionInput =
  | { type: "sheriff_vote"; targetSeat: number | null }
  | { type: "wolf_kill"; targetSeat: number | null }
  | { type: "hidden_mimic"; targetSeat: number | null }
  | { type: "mirror_inspect"; targetSeat: number | null }
  | { type: "guard_protect"; targetSeat: number | null }
  | { type: "witch_brew"; saveTarget: boolean; poisonTarget: number | null }
  | { type: "day_vote"; targetSeat: number | null }
  | { type: "hunter_shot"; targetSeat: number | null };

export interface SubmitActionInput {
  playerId: string;
  action: GameActionInput;
}

export interface SendChatInput {
  playerId: string;
  text: string;
}

export const rulesConfigSchema = z.object({
  discussionSeconds: z.number().int().min(30).max(600),
  voteSeconds: z.number().int().min(15).max(300),
  nightSeconds: z.number().int().min(20).max(300),
  deadCanSpeak: z.boolean(),
  witchCanSelfSaveFirstNight: z.boolean()
});

export const createRoomInputSchema = z.object({
  nickname: z.string().trim().min(1).max(24)
});

export const joinRoomInputSchema = createRoomInputSchema;

export const startRoomInputSchema = z.object({
  playerId: z.string().min(1)
});

export const updateRulesInputSchema = z.object({
  playerId: z.string().min(1),
  config: rulesConfigSchema
});

export const toggleSeatKindInputSchema = z.object({
  playerId: z.string().min(1),
  seat: z.number().int().min(1).max(MAX_PLAYERS),
  kind: z.enum(seatKinds)
});

export const submitActionInputSchema = z.object({
  playerId: z.string().min(1),
  action: z.discriminatedUnion("type", [
    z.object({
      type: z.literal("sheriff_vote"),
      targetSeat: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    }),
    z.object({
      type: z.literal("wolf_kill"),
      targetSeat: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    }),
    z.object({
      type: z.literal("hidden_mimic"),
      targetSeat: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    }),
    z.object({
      type: z.literal("mirror_inspect"),
      targetSeat: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    }),
    z.object({
      type: z.literal("guard_protect"),
      targetSeat: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    }),
    z.object({
      type: z.literal("witch_brew"),
      saveTarget: z.boolean(),
      poisonTarget: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    }),
    z.object({
      type: z.literal("day_vote"),
      targetSeat: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    }),
    z.object({
      type: z.literal("hunter_shot"),
      targetSeat: z.number().int().min(1).max(MAX_PLAYERS).nullable()
    })
  ])
});

export const sendChatInputSchema = z.object({
  playerId: z.string().min(1),
  text: z.string().trim().min(1).max(300)
});

export const defaultRulesConfig: RulesConfig = {
  discussionSeconds: 150,
  voteSeconds: 45,
  nightSeconds: 50,
  deadCanSpeak: true,
  witchCanSelfSaveFirstNight: true
};

export const roleAlignmentMap: Record<RoleId, Alignment> = {
  villager: "town",
  werewolf: "wolf",
  awakened_hidden_wolf: "wolf",
  mirror_girl: "town",
  witch: "town",
  guard: "town",
  hunter: "town"
};

export const roleDisplayMap: Record<RoleId, string> = {
  villager: "平民",
  werewolf: "狼人",
  awakened_hidden_wolf: "觉醒隐狼",
  mirror_girl: "魔镜少女",
  witch: "女巫",
  guard: "守卫",
  hunter: "猎人"
};

export function assertNever(value: never): never {
  throw new Error(`Unexpected value: ${String(value)}`);
}

