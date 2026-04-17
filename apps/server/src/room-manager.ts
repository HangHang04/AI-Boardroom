import { ScriptedAiDecisionProvider, type AiDecisionProvider } from "@boardroom/ai-runtime";
import {
  createGameState,
  forceProgress,
  getPhaseDurationSeconds,
  projectPrivateView,
  projectPublicGame,
  submitAction,
  toSystemMessages,
  type GameState
} from "@boardroom/game-core";
import {
  MAX_PLAYERS,
  ROOM_CODE_LENGTH,
  createRoomInputSchema,
  defaultRulesConfig,
  joinRoomInputSchema,
  sendChatInputSchema,
  startRoomInputSchema,
  submitActionInputSchema,
  toggleSeatKindInputSchema,
  updateRulesInputSchema,
  type ChatMessage,
  type CreateRoomInput,
  type RoomSnapshot,
  type RulesConfig,
  type SeatSnapshot,
  type SeatKind
} from "@boardroom/shared";

interface InternalRoom {
  code: string;
  status: "lobby" | "in_game" | "finished";
  hostPlayerId: string;
  config: RulesConfig;
  seats: SeatSnapshot[];
  game: GameState | null;
  messages: ChatMessage[];
  phaseEndsAt: number | null;
  phaseTimer: NodeJS.Timeout | null;
  aiTimer: NodeJS.Timeout | null;
  socketsByPlayerId: Map<string, Set<string>>;
}

interface SubscribeInput {
  roomCode: string;
  playerId: string;
  socketId: string;
}

export class RoomManager {
  private rooms = new Map<string, InternalRoom>();
  private aiProvider: AiDecisionProvider;
  private emitToSocket: ((socketId: string, eventName: string, payload: RoomSnapshot) => void) | null = null;
  private disconnectSocketImpl: ((socketId: string) => void) | null = null;

  constructor(aiProvider: AiDecisionProvider = new ScriptedAiDecisionProvider()) {
    this.aiProvider = aiProvider;
  }

  attachRealtime(
    emitToSocket: (socketId: string, eventName: string, payload: RoomSnapshot) => void,
    disconnectSocket: (socketId: string) => void
  ): void {
    this.emitToSocket = emitToSocket;
    this.disconnectSocketImpl = disconnectSocket;
  }

  createRoom(input: CreateRoomInput): { roomCode: string; playerId: string; snapshot: RoomSnapshot } {
    const parsed = createRoomInputSchema.parse(input);
    const roomCode = this.createRoomCode();
    const playerId = this.createHumanId();
    const seats = this.makeEmptySeats();

    seats[0] = {
      seat: 1,
      kind: "human",
      occupied: true,
      playerId,
      displayName: parsed.nickname,
      connected: true,
      ready: false,
      isHost: true,
      locked: false
    };

    const room: InternalRoom = {
      code: roomCode,
      status: "lobby",
      hostPlayerId: playerId,
      config: { ...defaultRulesConfig },
      seats,
      game: null,
      messages: [],
      phaseEndsAt: null,
      phaseTimer: null,
      aiTimer: null,
      socketsByPlayerId: new Map()
    };

    room.messages.push(this.systemMessage("房间已创建，等待 12 个座位配置完成。"));
    this.rooms.set(roomCode, room);
    return { roomCode, playerId, snapshot: this.buildSnapshot(room, playerId) };
  }

  joinRoom(roomCode: string, input: CreateRoomInput): { roomCode: string; playerId: string; snapshot: RoomSnapshot } {
    const parsed = joinRoomInputSchema.parse(input);
    const room = this.requireRoom(roomCode);

    if (room.status !== "lobby") {
      throw new Error("对局已经开始，无法加入");
    }

    const seat = room.seats.find((item) => item.kind === "human" && !item.occupied);
    if (!seat) {
      throw new Error("房间已满");
    }

    const playerId = this.createHumanId();
    seat.playerId = playerId;
    seat.displayName = parsed.nickname;
    seat.occupied = true;
    seat.connected = true;
    seat.ready = false;

    room.messages.push(this.systemMessage(`${parsed.nickname} 加入了房间，坐在 ${seat.seat} 号位。`));
    this.broadcastRoom(room.code);
    return { roomCode: room.code, playerId, snapshot: this.buildSnapshot(room, playerId) };
  }

  getSnapshot(roomCode: string, playerId: string | null): RoomSnapshot {
    const room = this.requireRoom(roomCode);
    return this.buildSnapshot(room, playerId);
  }

  updateRules(roomCode: string, payload: unknown): RoomSnapshot {
    const input = updateRulesInputSchema.parse(payload);
    const room = this.requireRoom(roomCode);
    this.assertHost(room, input.playerId);

    if (room.status !== "lobby") {
      throw new Error("开局后不可修改规则");
    }

    room.config = { ...input.config };
    room.messages.push(this.systemMessage("房主更新了房间规则。"));
    this.broadcastRoom(room.code);
    return this.buildSnapshot(room, input.playerId);
  }

  toggleSeatKind(roomCode: string, payload: unknown): RoomSnapshot {
    const input = toggleSeatKindInputSchema.parse(payload);
    const room = this.requireRoom(roomCode);
    this.assertHost(room, input.playerId);

    if (room.status !== "lobby") {
      throw new Error("开局后不可切换座位类型");
    }

    const seat = room.seats[input.seat - 1];
    if (!seat) {
      throw new Error("座位不存在");
    }
    if (seat.isHost) {
      throw new Error("房主座位不可切换为 AI");
    }
    if (seat.occupied && seat.kind === "human") {
      throw new Error("已有真人玩家的座位不可直接改成 AI");
    }

    if (input.kind === "ai_reserved") {
      seat.kind = "ai_reserved";
      seat.occupied = true;
      seat.playerId = `ai-seat-${seat.seat}`;
      seat.displayName = `镜像代理 ${seat.seat}`;
      seat.connected = true;
      seat.ready = true;
      seat.locked = true;
    } else {
      seat.kind = "human";
      seat.occupied = false;
      seat.playerId = null;
      seat.displayName = null;
      seat.connected = false;
      seat.ready = false;
      seat.locked = false;
    }

    room.messages.push(this.systemMessage(`房主将 ${seat.seat} 号位设为 ${input.kind === "ai_reserved" ? "AI 预留" : "真人座位"}。`));
    this.broadcastRoom(room.code);
    return this.buildSnapshot(room, input.playerId);
  }

  toggleReady(roomCode: string, playerId: string): RoomSnapshot {
    const room = this.requireRoom(roomCode);
    if (room.status !== "lobby") {
      throw new Error("开局后不可切换准备状态");
    }

    const seat = this.requirePlayerSeat(room, playerId);
    if (seat.kind !== "human") {
      throw new Error("AI 座位无需准备");
    }

    seat.ready = !seat.ready;
    room.messages.push(this.systemMessage(`${seat.displayName} ${seat.ready ? "已准备" : "取消准备"}。`));
    this.broadcastRoom(room.code);
    return this.buildSnapshot(room, playerId);
  }

  startGame(roomCode: string, payload: unknown): RoomSnapshot {
    const input = startRoomInputSchema.parse(payload);
    const room = this.requireRoom(roomCode);
    this.assertHost(room, input.playerId);

    if (room.status !== "lobby") {
      throw new Error("当前房间不能重复开局");
    }
    if (room.seats.some((seat) => !seat.occupied)) {
      throw new Error("必须补足 12 个座位后才能开局");
    }
    if (room.seats.some((seat) => seat.kind === "human" && !seat.ready)) {
      throw new Error("还有真人玩家未准备");
    }

    const players = room.seats.map((seat) => ({
      seat: seat.seat,
      playerId: seat.playerId as string,
      displayName: seat.displayName as string,
      kind: seat.kind
    }));

    const result = createGameState(players, room.config);
    room.status = "in_game";
    room.game = result.state;
    room.messages.push(...toSystemMessages(result.events));
    this.schedulePhaseTimer(room);
    this.queueAiTurn(room);
    this.broadcastRoom(room.code);
    return this.buildSnapshot(room, input.playerId);
  }

  sendChat(roomCode: string, payload: unknown): RoomSnapshot {
    const input = sendChatInputSchema.parse(payload);
    const room = this.requireRoom(roomCode);
    const seat = this.requirePlayerSeat(room, input.playerId);

    if (!this.canSpeak(room, seat.seat)) {
      throw new Error("当前阶段不可发言");
    }

    room.messages.push({
      id: this.createMessageId(),
      channel: "public",
      text: input.text,
      createdAt: Date.now(),
      authorName: seat.displayName as string,
      seat: seat.seat,
      recipientSeat: null
    });
    this.broadcastRoom(room.code);
    return this.buildSnapshot(room, input.playerId);
  }

  submitAction(roomCode: string, payload: unknown): RoomSnapshot {
    const input = submitActionInputSchema.parse(payload);
    const room = this.requireRoom(roomCode);
    const seat = this.requirePlayerSeat(room, input.playerId);

    if (!room.game) {
      throw new Error("对局尚未开始");
    }

    const result = submitAction(room.game, seat.seat, input.action);
    room.game = result.state;
    room.messages.push(...toSystemMessages(result.events));
    this.afterGameMutation(room);
    return this.buildSnapshot(room, input.playerId);
  }

  connectSocket(input: SubscribeInput): RoomSnapshot {
    const room = this.requireRoom(input.roomCode);
    const seat = this.requirePlayerSeat(room, input.playerId);
    seat.connected = true;
    room.socketsByPlayerId.set(input.playerId, room.socketsByPlayerId.get(input.playerId) ?? new Set());
    room.socketsByPlayerId.get(input.playerId)?.add(input.socketId);
    if (room.game) {
      const player = room.game.players.find((item) => item.playerId === input.playerId);
      if (player) {
        player.connected = true;
      }
    }

    this.broadcastRoom(room.code);
    return this.buildSnapshot(room, input.playerId);
  }

  disconnectSocket(socketId: string): void {
    for (const room of this.rooms.values()) {
      for (const [playerId, sockets] of room.socketsByPlayerId.entries()) {
        if (!sockets.has(socketId)) {
          continue;
        }

        sockets.delete(socketId);
        if (sockets.size === 0) {
          room.socketsByPlayerId.delete(playerId);
          const seat = room.seats.find((item) => item.playerId === playerId);
          if (seat) {
            seat.connected = false;
          }
          if (room.game) {
            const player = room.game.players.find((item) => item.playerId === playerId);
            if (player) {
              player.connected = false;
            }
          }
          this.broadcastRoom(room.code);
        }
        return;
      }
    }
  }

  private afterGameMutation(room: InternalRoom): void {
    if (!room.game) {
      return;
    }

    if (room.game.phase === "GameOver") {
      room.status = "finished";
      this.clearPhaseTimer(room);
    } else {
      this.schedulePhaseTimer(room);
      this.queueAiTurn(room);
    }

    this.broadcastRoom(room.code);
  }

  private canSpeak(room: InternalRoom, seatNumber: number): boolean {
    if (room.status === "lobby") {
      return true;
    }
    if (!room.game) {
      return false;
    }

    const player = room.game.players.find((item) => item.seat === seatNumber);
    if (!player) {
      return false;
    }
    if (room.game.phase !== "DayDiscussion") {
      return false;
    }
    return player.alive || room.config.deadCanSpeak;
  }

  private buildSnapshot(room: InternalRoom, playerId: string | null): RoomSnapshot {
    const viewerSeat = playerId ? room.seats.find((seat) => seat.playerId === playerId) ?? null : null;
    const viewerSeatNumber = viewerSeat?.seat ?? null;

    return {
      roomCode: room.code,
      status: room.status,
      hostSeat: room.seats.find((seat) => seat.isHost)?.seat ?? null,
      seats: room.seats.map((seat) => ({ ...seat })),
      config: room.config,
      publicGame: room.game ? projectPublicGame(room.game, room.phaseEndsAt) : null,
      privateView: room.game && viewerSeatNumber ? projectPrivateView(room.game, viewerSeatNumber) : null,
      visibleMessages: room.messages.filter((message) => message.channel !== "private" || message.recipientSeat === viewerSeatNumber),
      you: playerId
        ? {
            playerId,
            seat: viewerSeatNumber,
            isHost: room.hostPlayerId === playerId
          }
        : null
    };
  }

  private requireRoom(roomCode: string): InternalRoom {
    const room = this.rooms.get(roomCode.toUpperCase());
    if (!room) {
      throw new Error("房间不存在");
    }
    return room;
  }

  private requirePlayerSeat(room: InternalRoom, playerId: string): SeatSnapshot {
    const seat = room.seats.find((item) => item.playerId === playerId);
    if (!seat) {
      throw new Error("玩家不在该房间中");
    }
    return seat;
  }

  private assertHost(room: InternalRoom, playerId: string): void {
    if (room.hostPlayerId !== playerId) {
      throw new Error("只有房主可执行该操作");
    }
  }

  private schedulePhaseTimer(room: InternalRoom): void {
    this.clearPhaseTimer(room);
    if (!room.game) {
      room.phaseEndsAt = null;
      return;
    }

    const durationSeconds = getPhaseDurationSeconds(room.game);
    if (durationSeconds <= 0) {
      room.phaseEndsAt = null;
      return;
    }

    room.phaseEndsAt = Date.now() + durationSeconds * 1000;
    room.phaseTimer = setTimeout(() => {
      if (!room.game) {
        return;
      }
      const result = forceProgress(room.game);
      room.game = result.state;
      room.messages.push(...toSystemMessages(result.events));
      this.afterGameMutation(room);
    }, durationSeconds * 1000);
  }

  private clearPhaseTimer(room: InternalRoom): void {
    if (room.phaseTimer) {
      clearTimeout(room.phaseTimer);
      room.phaseTimer = null;
    }
  }

  private queueAiTurn(room: InternalRoom): void {
    if (room.aiTimer) {
      clearTimeout(room.aiTimer);
    }
    room.aiTimer = setTimeout(() => {
      void this.runSingleAiTurn(room.code);
    }, 900);
  }

  private async runSingleAiTurn(roomCode: string): Promise<void> {
    const room = this.rooms.get(roomCode);
    if (!room || !room.game || room.status !== "in_game") {
      return;
    }

    const aiSeat = room.seats.find((seat) => seat.kind === "ai_reserved" && seat.occupied);
    if (!aiSeat?.playerId) {
      return;
    }

    const snapshot = this.buildSnapshot(room, aiSeat.playerId);
    if (!snapshot.privateView || !snapshot.publicGame || snapshot.privateView.allowedActions.length === 0) {
      return;
    }

    const nextAction = await this.aiProvider.decide({
      roomCode: room.code,
      seat: snapshot.privateView.seat,
      privateView: snapshot.privateView,
      publicGame: snapshot.publicGame,
      room: snapshot
    });

    if (!nextAction) {
      return;
    }

    try {
      this.submitAction(room.code, { playerId: aiSeat.playerId, action: nextAction });
    } catch {
      return;
    }
  }

  private makeEmptySeats(): SeatSnapshot[] {
    return Array.from({ length: MAX_PLAYERS }, (_, index) => ({
      seat: index + 1,
      kind: "human" as SeatKind,
      occupied: false,
      playerId: null,
      displayName: null,
      connected: false,
      ready: false,
      isHost: false,
      locked: false
    }));
  }

  private createRoomCode(): string {
    const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    let code = "";
    do {
      code = Array.from({ length: ROOM_CODE_LENGTH }, () => alphabet[Math.floor(Math.random() * alphabet.length)]).join("");
    } while (this.rooms.has(code));
    return code;
  }

  private createHumanId(): string {
    return `p_${Math.random().toString(36).slice(2, 11)}`;
  }

  private createMessageId(): string {
    return `msg_${Math.random().toString(36).slice(2, 11)}`;
  }

  private systemMessage(text: string): ChatMessage {
    return {
      id: this.createMessageId(),
      channel: "system",
      text,
      createdAt: Date.now(),
      authorName: "系统",
      seat: null,
      recipientSeat: null
    };
  }

  private broadcastRoom(roomCode: string): void {
    const room = this.rooms.get(roomCode);
    if (!room || !this.emitToSocket) {
      return;
    }

    for (const [playerId, sockets] of room.socketsByPlayerId.entries()) {
      const snapshot = this.buildSnapshot(room, playerId);
      for (const socketId of sockets) {
        this.emitToSocket(socketId, "room:snapshot", snapshot);
      }
    }
  }
}
