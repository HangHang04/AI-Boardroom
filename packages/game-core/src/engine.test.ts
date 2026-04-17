import { defaultRulesConfig } from "@boardroom/shared";
import { describe, expect, it } from "vitest";
import { createGameState, forceProgress, projectPrivateView, submitAction, type GameSeatInput, type GameState } from "./index";

function makeSeats(): GameSeatInput[] {
  return Array.from({ length: 12 }, (_, index) => ({
    seat: index + 1,
    playerId: `player-${index + 1}`,
    displayName: `玩家${index + 1}`,
    kind: "human" as const
  }));
}

function scriptedState(roles: GameState["players"][number]["role"][]): GameState {
  const base = createGameState(makeSeats(), defaultRulesConfig, () => 0.5).state;
  base.players.forEach((player, index) => {
    player.role = roles[index]!;
    player.joinedWolfPack = player.role === "werewolf";
  });
  base.publicEvents = [];
  base.privateEvents = {};
  base.sheriffVotes = {};
  base.dayVotes = {};
  base.phase = "NightAction";
  base.night = 1;
  return base;
}

describe("mirror-hidden rules", () => {
  it("mirror girl sees awakened hidden wolf before mimic and visible role after mimic", () => {
    let state = scriptedState([
      "mirror_girl",
      "awakened_hidden_wolf",
      "villager",
      "villager",
      "villager",
      "villager",
      "werewolf",
      "werewolf",
      "werewolf",
      "witch",
      "guard",
      "hunter"
    ]);

    state = submitAction(state, 1, { type: "mirror_inspect", targetSeat: 2 }).state;
    state = submitAction(state, 2, { type: "hidden_mimic", targetSeat: null }).state;
    state = submitAction(state, 7, { type: "wolf_kill", targetSeat: 4 }).state;
    state = submitAction(state, 8, { type: "wolf_kill", targetSeat: 4 }).state;
    state = submitAction(state, 9, { type: "wolf_kill", targetSeat: 4 }).state;
    state = submitAction(state, 10, { type: "witch_brew", saveTarget: false, poisonTarget: null }).state;
    state = submitAction(state, 11, { type: "guard_protect", targetSeat: null }).state;

    expect(projectPrivateView(state, 1).privateLog.some((entry) => entry.text.includes("觉醒隐狼"))).toBe(true);

    state.phase = "NightAction";
    state.night = 2;
    state.nightState = {
      wolfVotes: {},
      hiddenMimicTargets: {},
      guardTargets: {},
      mirrorTargets: {},
      witchBrews: {}
    };

    state = submitAction(state, 1, { type: "mirror_inspect", targetSeat: 2 }).state;
    state = submitAction(state, 2, { type: "hidden_mimic", targetSeat: 3 }).state;
    state = submitAction(state, 7, { type: "wolf_kill", targetSeat: 5 }).state;
    state = submitAction(state, 8, { type: "wolf_kill", targetSeat: 5 }).state;
    state = submitAction(state, 9, { type: "wolf_kill", targetSeat: 5 }).state;
    state = submitAction(state, 10, { type: "witch_brew", saveTarget: false, poisonTarget: null }).state;
    state = submitAction(state, 11, { type: "guard_protect", targetSeat: null }).state;

    expect(projectPrivateView(state, 1).privateLog.some((entry) => entry.text.includes("平民"))).toBe(true);
  });

  it("hidden wolf inherits copied skill on the following night", () => {
    let state = scriptedState([
      "mirror_girl",
      "awakened_hidden_wolf",
      "guard",
      "villager",
      "villager",
      "villager",
      "werewolf",
      "werewolf",
      "werewolf",
      "witch",
      "villager",
      "hunter"
    ]);

    state = submitAction(state, 2, { type: "hidden_mimic", targetSeat: 3 }).state;
    state = submitAction(state, 1, { type: "mirror_inspect", targetSeat: 2 }).state;
    state = submitAction(state, 7, { type: "wolf_kill", targetSeat: 4 }).state;
    state = submitAction(state, 8, { type: "wolf_kill", targetSeat: 4 }).state;
    state = submitAction(state, 9, { type: "wolf_kill", targetSeat: 4 }).state;
    state = submitAction(state, 10, { type: "witch_brew", saveTarget: false, poisonTarget: null }).state;
    state = submitAction(state, 3, { type: "guard_protect", targetSeat: null }).state;

    expect(projectPrivateView(state, 2).allowedActions.some((item) => item.kind === "guard_protect")).toBe(false);

    state.phase = "NightAction";
    state.night = 2;
    state.nightState = {
      wolfVotes: {},
      hiddenMimicTargets: {},
      guardTargets: {},
      mirrorTargets: {},
      witchBrews: {}
    };

    expect(projectPrivateView(state, 2).allowedActions.some((item) => item.kind === "guard_protect")).toBe(true);
  });

  it("guard protects, witch poisons, and hunter chains through death resolution", () => {
    let state = scriptedState([
      "mirror_girl",
      "awakened_hidden_wolf",
      "villager",
      "villager",
      "villager",
      "villager",
      "werewolf",
      "werewolf",
      "werewolf",
      "witch",
      "guard",
      "hunter"
    ]);

    state = submitAction(state, 7, { type: "wolf_kill", targetSeat: 12 }).state;
    state = submitAction(state, 8, { type: "wolf_kill", targetSeat: 12 }).state;
    state = submitAction(state, 9, { type: "wolf_kill", targetSeat: 12 }).state;
    state = submitAction(state, 10, { type: "witch_brew", saveTarget: false, poisonTarget: 7 }).state;
    state = submitAction(state, 11, { type: "guard_protect", targetSeat: 1 }).state;
    state = submitAction(state, 1, { type: "mirror_inspect", targetSeat: 7 }).state;
    state = submitAction(state, 2, { type: "hidden_mimic", targetSeat: null }).state;

    expect(state.phase).toBe("ResolveDeaths");
    expect(state.pendingHunterShots).toContain(12);
    expect(state.players.find((item) => item.seat === 7)?.alive).toBe(false);

    state = submitAction(state, 12, { type: "hunter_shot", targetSeat: 8 }).state;
    expect(state.players.find((item) => item.seat === 8)?.alive).toBe(false);
  });

  it("day vote eliminates and progresses to next night", () => {
    let state = createGameState(makeSeats(), defaultRulesConfig, () => 0.5).state;

    for (const player of state.players) {
      state = submitAction(state, player.seat, { type: "sheriff_vote", targetSeat: player.seat === 2 ? 1 : 2 }).state;
    }

    expect(state.phase).toBe("NightAction");
    state = forceProgress(state).state;
    expect(state.phase).toBe("DayDiscussion");

    state = forceProgress(state).state;
    expect(state.phase).toBe("DayVote");

    for (const player of state.players.filter((item) => item.alive)) {
      state = submitAction(state, player.seat, { type: "day_vote", targetSeat: player.seat === 2 ? 1 : 2 }).state;
    }

    expect(["NightAction", "ResolveDeaths", "GameOver"]).toContain(state.phase);
  });
});
