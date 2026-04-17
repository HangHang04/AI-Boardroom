import type { GameActionInput, PrivatePlayerView, PublicGameView, RoomSnapshot } from "@boardroom/shared";

export interface AiDecisionContext {
  roomCode: string;
  seat: number;
  privateView: PrivatePlayerView;
  publicGame: PublicGameView;
  room: RoomSnapshot;
}

export interface AiDecisionProvider {
  decide(context: AiDecisionContext): Promise<GameActionInput | null>;
}

function pickRandom<T>(items: T[]): T | null {
  if (items.length === 0) {
    return null;
  }

  return items[Math.floor(Math.random() * items.length)] ?? null;
}

export class ScriptedAiDecisionProvider implements AiDecisionProvider {
  async decide(context: AiDecisionContext): Promise<GameActionInput | null> {
    const { privateView, publicGame } = context;
    const aliveOtherSeats = publicGame.players
      .filter((player) => player.alive && player.seat !== privateView.seat)
      .map((player) => player.seat);

    const wolfTargets = publicGame.players
      .filter((player) => player.alive && player.seat !== privateView.seat && !privateView.wolfMates.includes(player.seat))
      .map((player) => player.seat);

    for (const action of privateView.allowedActions) {
      switch (action.kind) {
        case "sheriff_vote":
          return { type: "sheriff_vote", targetSeat: pickRandom(aliveOtherSeats) };
        case "wolf_kill":
          return { type: "wolf_kill", targetSeat: pickRandom(wolfTargets) };
        case "hidden_mimic":
          return { type: "hidden_mimic", targetSeat: pickRandom(aliveOtherSeats) };
        case "mirror_inspect":
          return { type: "mirror_inspect", targetSeat: pickRandom(aliveOtherSeats) };
        case "guard_protect":
          return { type: "guard_protect", targetSeat: pickRandom(aliveOtherSeats) };
        case "witch_brew":
          return { type: "witch_brew", saveTarget: Math.random() > 0.4, poisonTarget: Math.random() > 0.7 ? pickRandom(aliveOtherSeats) : null };
        case "day_vote":
          return { type: "day_vote", targetSeat: pickRandom(aliveOtherSeats) };
        case "hunter_shot":
          return { type: "hunter_shot", targetSeat: pickRandom(aliveOtherSeats) };
        default:
          return null;
      }
    }

    return null;
  }
}
