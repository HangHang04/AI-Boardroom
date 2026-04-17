import {
  MAX_PLAYERS,
  roleAlignmentMap,
  roleDisplayMap,
  type AllowedAction,
  type GameActionInput
} from "@boardroom/shared";
import {
  allAliveHaveVoted,
  allNightActorsSubmitted,
  appendEvents,
  calculateWinner,
  canUseHunterShot,
  createEvent,
  emptyNightState,
  getEffectiveAbilityRole,
  getInspectionRole,
  getPlayer,
  getWolfSeats,
  isAliveSeat,
  resolvePlurality,
  roleDeck,
  roleText,
  shuffle
} from "./helpers";
import type {
  GameEvent,
  GameSeatInput,
  GameState,
  TransitionResult
} from "./types";

function beginNight(state: GameState, nextNight: number): GameEvent[] {
  state.phase = "NightAction";
  state.night = nextNight;
  state.nightState = emptyNightState();
  return [createEvent(`第 ${nextNight} 夜开始。`, "public")];
}

function beginDayDiscussion(state: GameState): GameEvent[] {
  state.phase = "DayDiscussion";
  state.day = state.night;
  state.dayVotes = {};
  return [createEvent(`天亮了，进入第 ${state.day} 天白天讨论。`, "public")];
}

function getAllowedNightActions(state: GameState, seat: number): AllowedAction["kind"][] {
  const player = getPlayer(state, seat);

  if (!player.alive) {
    return [];
  }

  const actions: AllowedAction["kind"][] = [];

  if (getWolfSeats(state).includes(seat)) {
    actions.push("wolf_kill");
  }

  if (player.role === "awakened_hidden_wolf" && !player.usedAbilities.hiddenMimic) {
    actions.push("hidden_mimic");
  }

  const abilityRole = getEffectiveAbilityRole(player, state.night);

  if (abilityRole === "mirror_girl") {
    actions.push("mirror_inspect");
  }
  if (abilityRole === "guard") {
    actions.push("guard_protect");
  }
  if (abilityRole === "witch") {
    actions.push("witch_brew");
  }

  return actions;
}

function ensureCanTargetAliveSeat(state: GameState, actorSeat: number, targetSeat: number | null): void {
  if (targetSeat == null) {
    return;
  }

  if (targetSeat === actorSeat || !isAliveSeat(state, targetSeat)) {
    throw new Error("目标必须是其他存活玩家");
  }
}

function setVote(votes: Record<number, number | null>, actorSeat: number, targetSeat: number | null): void {
  votes[actorSeat] = targetSeat;
}

function markDeaths(state: GameState, deadSeats: number[], phase: "NightAction" | "DayVote" | "ResolveDeaths"): GameEvent[] {
  const events: GameEvent[] = [];
  const uniqueDeadSeats = [...new Set(deadSeats)];

  for (const seat of uniqueDeadSeats) {
    const player = getPlayer(state, seat);
    if (!player.alive) {
      continue;
    }

    player.alive = false;
    player.eliminatedAtPhase = phase;
    events.push(createEvent(`座位 ${seat}（${player.displayName}）出局。`, "public"));

    if (canUseHunterShot(player, state.night)) {
      state.pendingHunterShots.push(player.seat);
      events.push(createEvent("你可在离场前发动猎人技能。", "private", player.seat));
    }
  }

  return events;
}

function finalizeDeathsAndAdvance(state: GameState, sourcePhase: "NightAction" | "DayVote"): GameEvent[] {
  const events: GameEvent[] = [];

  if (state.pendingHunterShots.length > 0) {
    state.phase = "ResolveDeaths";
    events.push(createEvent(`座位 ${state.pendingHunterShots[0]} 可发动猎人技能。`, "public"));
    return events;
  }

  const winner = calculateWinner(state);
  if (winner) {
    state.phase = "GameOver";
    state.winner = winner;
    events.push(createEvent(winner === "town" ? "好人阵营获胜。" : "狼人阵营获胜。", "public"));
    return events;
  }

  if (sourcePhase === "NightAction") {
    events.push(...beginDayDiscussion(state));
  } else {
    events.push(...beginNight(state, state.night + 1));
  }

  return events;
}

function resolveNightPhase(state: GameState): GameEvent[] {
  const events: GameEvent[] = [];

  for (const [actorSeatKey, targetSeat] of Object.entries(state.nightState.hiddenMimicTargets)) {
    const actorSeat = Number(actorSeatKey);
    const hiddenWolf = getPlayer(state, actorSeat);
    if (!hiddenWolf.alive || hiddenWolf.role !== "awakened_hidden_wolf" || hiddenWolf.usedAbilities.hiddenMimic || targetSeat == null) {
      continue;
    }

    const target = getPlayer(state, targetSeat);
    hiddenWolf.mimic = {
      targetSeat,
      visibleRole: target.role,
      inheritedRole: target.role,
      activatedNight: state.night + 1
    };
    hiddenWolf.joinedWolfPack = true;
    hiddenWolf.usedAbilities.hiddenMimic = true;
    events.push(
      createEvent(
        `你模仿了座位 ${targetSeat}，魔镜将显示你为${roleText(target.role)}，继承技能会在第 ${state.night + 1} 夜生效。`,
        "private",
        actorSeat
      )
    );
  }

  for (const [actorSeatKey, targetSeat] of Object.entries(state.nightState.mirrorTargets)) {
    const actorSeat = Number(actorSeatKey);
    if (!isAliveSeat(state, targetSeat)) {
      continue;
    }

    const target = getPlayer(state, targetSeat);
    events.push(
      createEvent(
        `魔镜显示：座位 ${targetSeat} 的具体身份是 ${roleDisplayMap[getInspectionRole(target)]}。`,
        "private",
        actorSeat
      )
    );
  }

  const guardedSeats = new Set<number>();
  for (const [actorSeatKey, targetSeat] of Object.entries(state.nightState.guardTargets)) {
    const guard = getPlayer(state, Number(actorSeatKey));
    guard.lastGuardedSeat = targetSeat ?? null;
    if (targetSeat != null && isAliveSeat(state, targetSeat)) {
      guardedSeats.add(targetSeat);
    }
  }

  const wolfVictim = resolvePlurality(state.nightState.wolfVotes);
  let saved = false;
  const poisonedSeats = new Set<number>();

  for (const [actorSeatKey, brew] of Object.entries(state.nightState.witchBrews)) {
    const witch = getPlayer(state, Number(actorSeatKey));

    if (brew.saveTarget && wolfVictim != null && !witch.usedAbilities.witchHeal) {
      witch.usedAbilities.witchHeal = true;
      saved = true;
      events.push(createEvent("你使用了解药。", "private", witch.seat));
    }

    if (brew.poisonTarget != null && isAliveSeat(state, brew.poisonTarget) && !witch.usedAbilities.witchPoison) {
      witch.usedAbilities.witchPoison = true;
      poisonedSeats.add(brew.poisonTarget);
      events.push(createEvent(`你对座位 ${brew.poisonTarget} 使用了毒药。`, "private", witch.seat));
    }
  }

  const deadSeats: number[] = [];
  if (wolfVictim != null && !guardedSeats.has(wolfVictim) && !saved) {
    deadSeats.push(wolfVictim);
  }
  for (const seat of poisonedSeats) {
    deadSeats.push(seat);
  }

  if (deadSeats.length === 0) {
    events.push(createEvent("昨夜平安夜。", "public"));
  } else {
    events.push(createEvent(`昨夜共有 ${[...new Set(deadSeats)].length} 人死亡。`, "public"));
  }

  events.push(...markDeaths(state, deadSeats, "NightAction"));
  events.push(...finalizeDeathsAndAdvance(state, "NightAction"));
  return events;
}

function resolveDayVotePhase(state: GameState): GameEvent[] {
  const events: GameEvent[] = [];
  const targetSeat = resolvePlurality(state.dayVotes);

  if (targetSeat == null) {
    events.push(createEvent("放逐投票平票或弃票，今日无人出局。", "public"));
  } else {
    events.push(createEvent(`放逐投票生效，座位 ${targetSeat} 被公投出局。`, "public"));
    events.push(...markDeaths(state, [targetSeat], "DayVote"));
  }

  events.push(...finalizeDeathsAndAdvance(state, "DayVote"));
  return events;
}

function maybeAutoProgress(state: GameState): TransitionResult | null {
  if (state.phase === "SheriffElection" && allAliveHaveVoted(state, state.sheriffVotes)) {
    return forceProgress(state);
  }
  if (state.phase === "NightAction" && allNightActorsSubmitted(state, (currentState, seat) => getAllowedNightActions(currentState, seat))) {
    return forceProgress(state);
  }
  if (state.phase === "DayVote" && allAliveHaveVoted(state, state.dayVotes)) {
    return forceProgress(state);
  }
  if (state.phase === "ResolveDeaths" && state.pendingHunterShots.length === 0) {
    return forceProgress(state);
  }
  return null;
}

export function createGameState(seats: GameSeatInput[], config: GameState["config"], rng: () => number = Math.random): TransitionResult {
  if (seats.length !== MAX_PLAYERS) {
    throw new Error("镜隐迷踪必须以 12 人开局");
  }

  const assignedRoles = shuffle(roleDeck, rng);
  const players = seats
    .slice()
    .sort((left, right) => left.seat - right.seat)
    .map((seat, index) => ({
      seat: seat.seat,
      playerId: seat.playerId,
      displayName: seat.displayName,
      kind: seat.kind,
      role: assignedRoles[index]!,
      alive: true,
      connected: true,
      sheriff: false,
      joinedWolfPack: assignedRoles[index] === "werewolf",
      eliminatedAtPhase: null,
      mimic: null,
      usedAbilities: {
        witchHeal: false,
        witchPoison: false,
        hunterShot: false,
        hiddenMimic: false
      },
      lastGuardedSeat: null
    }));

  const state: GameState = {
    phase: "SheriffElection",
    day: 1,
    night: 0,
    config,
    players,
    sheriffSeat: null,
    publicEvents: [],
    privateEvents: {},
    sheriffVotes: {},
    dayVotes: {},
    nightState: emptyNightState(),
    pendingHunterShots: [],
    winner: null
  };

  const startEvents = [
    createEvent("镜隐迷踪开局成功，进入警长竞选。", "public"),
    ...players.map((player) =>
      createEvent(
        `你的身份是 ${roleText(player.role)}。${
          player.role === "awakened_hidden_wolf"
            ? "你初始不参与狼队夜刀，可在夜晚模仿一名玩家，次夜继承其技能。"
            : ""
        }`,
        "private",
        player.seat
      )
    )
  ];

  appendEvents(state, startEvents);
  return { state, events: startEvents };
}

export function getPhaseDurationSeconds(state: GameState): number {
  switch (state.phase) {
    case "SheriffElection":
    case "DayVote":
      return state.config.voteSeconds;
    case "NightAction":
      return state.config.nightSeconds;
    case "DayDiscussion":
      return state.config.discussionSeconds;
    case "ResolveDeaths":
      return Math.min(30, state.config.voteSeconds);
    case "Lobby":
    case "GameOver":
      return 0;
    default:
      return 0;
  }
}

export function getAllowedActions(state: GameState, seat: number): AllowedAction[] {
  const player = getPlayer(state, seat);
  if (state.phase === "GameOver") {
    return [];
  }

  if (state.phase === "SheriffElection") {
    return player.alive
      ? [{ kind: "sheriff_vote", label: "投警长票", minTargets: 0, maxTargets: 1, canSkip: true }]
      : [];
  }

  if (state.phase === "NightAction") {
    return getAllowedNightActions(state, seat).map((kind) => ({
      kind,
      label:
        kind === "wolf_kill"
          ? "狼人刀人"
          : kind === "hidden_mimic"
            ? "觉醒隐狼模仿"
            : kind === "mirror_inspect"
              ? "魔镜查验"
              : kind === "guard_protect"
                ? "守卫守护"
                : "女巫用药",
      minTargets: 0,
      maxTargets: 1,
      canSkip: true
    }));
  }

  if (state.phase === "DayVote") {
    return player.alive
      ? [{ kind: "day_vote", label: "放逐投票", minTargets: 0, maxTargets: 1, canSkip: true }]
      : [];
  }

  if (state.phase === "ResolveDeaths" && state.pendingHunterShots[0] === seat) {
    return [{ kind: "hunter_shot", label: "猎人开枪", minTargets: 0, maxTargets: 1, canSkip: true }];
  }

  return [];
}

export function submitAction(state: GameState, actorSeat: number, action: GameActionInput): TransitionResult {
  const nextState = structuredClone(state) as GameState;
  const actor = getPlayer(nextState, actorSeat);
  const events: GameEvent[] = [];

  switch (action.type) {
    case "sheriff_vote":
      if (nextState.phase !== "SheriffElection" || !actor.alive) {
        throw new Error("当前不可投警长票");
      }
      ensureCanTargetAliveSeat(nextState, actorSeat, action.targetSeat);
      setVote(nextState.sheriffVotes, actorSeat, action.targetSeat);
      events.push(createEvent("你提交了警长票。", "private", actorSeat));
      break;
    case "wolf_kill":
      if (nextState.phase !== "NightAction" || !getWolfSeats(nextState).includes(actorSeat)) {
        throw new Error("当前不可执行狼人击杀");
      }
      ensureCanTargetAliveSeat(nextState, actorSeat, action.targetSeat);
      nextState.nightState.wolfVotes[actorSeat] = action.targetSeat;
      events.push(createEvent("你提交了夜刀目标。", "private", actorSeat));
      break;
    case "hidden_mimic":
      if (nextState.phase !== "NightAction" || actor.role !== "awakened_hidden_wolf" || actor.usedAbilities.hiddenMimic) {
        throw new Error("当前不可模仿");
      }
      ensureCanTargetAliveSeat(nextState, actorSeat, action.targetSeat);
      nextState.nightState.hiddenMimicTargets[actorSeat] = action.targetSeat;
      events.push(createEvent("你提交了模仿目标。", "private", actorSeat));
      break;
    case "mirror_inspect":
      if (nextState.phase !== "NightAction" || getEffectiveAbilityRole(actor, nextState.night) !== "mirror_girl") {
        throw new Error("当前不可查验");
      }
      ensureCanTargetAliveSeat(nextState, actorSeat, action.targetSeat);
      nextState.nightState.mirrorTargets[actorSeat] = action.targetSeat;
      events.push(createEvent("你提交了查验目标。", "private", actorSeat));
      break;
    case "guard_protect":
      if (nextState.phase !== "NightAction" || getEffectiveAbilityRole(actor, nextState.night) !== "guard") {
        throw new Error("当前不可守护");
      }
      if (action.targetSeat != null) {
        if (!isAliveSeat(nextState, action.targetSeat)) {
          throw new Error("守护目标必须存活");
        }
        if (actor.lastGuardedSeat != null && actor.lastGuardedSeat === action.targetSeat) {
          throw new Error("守卫不能连续两夜守护同一目标");
        }
      }
      nextState.nightState.guardTargets[actorSeat] = action.targetSeat;
      events.push(createEvent("你提交了守护目标。", "private", actorSeat));
      break;
    case "witch_brew": {
      if (nextState.phase !== "NightAction" || getEffectiveAbilityRole(actor, nextState.night) !== "witch") {
        throw new Error("当前不可使用女巫技能");
      }
      if (action.poisonTarget != null) {
        ensureCanTargetAliveSeat(nextState, actorSeat, action.poisonTarget);
      }
      const currentWolfVictim = resolvePlurality(nextState.nightState.wolfVotes);
      if (action.saveTarget && currentWolfVictim == null) {
        throw new Error("本夜没有可救目标");
      }
      if (
        action.saveTarget &&
        currentWolfVictim === actorSeat &&
        nextState.night === 1 &&
        !nextState.config.witchCanSelfSaveFirstNight
      ) {
        throw new Error("本局设置禁止首夜自救");
      }
      nextState.nightState.witchBrews[actorSeat] = {
        saveTarget: action.saveTarget,
        poisonTarget: action.poisonTarget
      };
      events.push(createEvent("你提交了女巫用药结果。", "private", actorSeat));
      break;
    }
    case "day_vote":
      if (nextState.phase !== "DayVote" || !actor.alive) {
        throw new Error("当前不可投放逐票");
      }
      ensureCanTargetAliveSeat(nextState, actorSeat, action.targetSeat);
      setVote(nextState.dayVotes, actorSeat, action.targetSeat);
      events.push(createEvent("你提交了放逐票。", "private", actorSeat));
      break;
    case "hunter_shot":
      if (nextState.phase !== "ResolveDeaths" || nextState.pendingHunterShots[0] !== actorSeat) {
        throw new Error("当前不可开枪");
      }
      if (action.targetSeat != null) {
        ensureCanTargetAliveSeat(nextState, actorSeat, action.targetSeat);
        events.push(createEvent(`座位 ${actorSeat} 开枪带走了座位 ${action.targetSeat}。`, "public"));
        events.push(...markDeaths(nextState, [action.targetSeat], "ResolveDeaths"));
      } else {
        events.push(createEvent(`座位 ${actorSeat} 放弃开枪。`, "public"));
      }
      actor.usedAbilities.hunterShot = true;
      nextState.pendingHunterShots.shift();
      break;
    default:
      break;
  }

  const progressed = maybeAutoProgress(nextState);
  if (progressed) {
    appendEvents(progressed.state, events);
    return { state: progressed.state, events: [...events, ...progressed.events] };
  }

  appendEvents(nextState, events);
  return { state: nextState, events };
}

export function forceProgress(state: GameState): TransitionResult {
  const nextState = structuredClone(state) as GameState;
  const events: GameEvent[] = [];

  switch (nextState.phase) {
    case "SheriffElection": {
      const sheriffSeat = resolvePlurality(nextState.sheriffVotes);
      nextState.sheriffSeat = sheriffSeat;
      for (const player of nextState.players) {
        player.sheriff = player.seat === sheriffSeat;
      }
      events.push(
        createEvent(
          sheriffSeat == null ? "警长竞选平票或弃票，本局无警长。" : `座位 ${sheriffSeat} 当选警长。`,
          "public"
        )
      );
      events.push(...beginNight(nextState, 1));
      break;
    }
    case "NightAction":
      events.push(...resolveNightPhase(nextState));
      break;
    case "DayDiscussion":
      nextState.phase = "DayVote";
      events.push(createEvent("讨论结束，进入放逐投票。", "public"));
      break;
    case "DayVote":
      events.push(...resolveDayVotePhase(nextState));
      break;
    case "ResolveDeaths":
      events.push(...finalizeDeathsAndAdvance(nextState, "DayVote"));
      break;
    case "Lobby":
    case "GameOver":
      break;
    default:
      break;
  }

  appendEvents(nextState, events);
  return { state: nextState, events };
}
