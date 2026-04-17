import { useEffect, useMemo, useRef, useState } from "react";
import { io, type Socket } from "socket.io-client";
import { roleDisplayMap, type AllowedAction, type RoomSnapshot, type RulesConfig, type SeatSnapshot } from "@boardroom/shared";

const SESSION_KEY = "mirror-hidden-session";

interface Session {
  roomCode: string;
  playerId: string;
}

function loadSession(): Session | null {
  const raw = localStorage.getItem(SESSION_KEY);
  if (!raw) {
    return null;
  }

  try {
    return JSON.parse(raw) as Session;
  } catch {
    return null;
  }
}

function saveSession(session: Session | null): void {
  if (!session) {
    localStorage.removeItem(SESSION_KEY);
    return;
  }
  localStorage.setItem(SESSION_KEY, JSON.stringify(session));
}

async function api<T>(path: string, init?: RequestInit): Promise<T> {
  const response = await fetch(path, {
    ...init,
    headers: {
      "Content-Type": "application/json",
      ...(init?.headers ?? {})
    }
  });

  if (!response.ok) {
    const text = await response.text();
    throw new Error(text || "请求失败");
  }

  return response.json() as Promise<T>;
}

function countdownText(phaseEndsAt: number | null, now: number): string {
  if (!phaseEndsAt) {
    return "--";
  }
  const remaining = Math.max(0, Math.ceil((phaseEndsAt - now) / 1000));
  const minutes = Math.floor(remaining / 60);
  const seconds = remaining % 60;
  return `${String(minutes).padStart(2, "0")}:${String(seconds).padStart(2, "0")}`;
}

function seatLabel(seat: SeatSnapshot): string {
  if (!seat.occupied) {
    return "空位";
  }
  return seat.displayName ?? (seat.kind === "ai_reserved" ? "AI 预留" : "已占用");
}

export function App() {
  const [session, setSession] = useState<Session | null>(() => loadSession());
  const [snapshot, setSnapshot] = useState<RoomSnapshot | null>(null);
  const [error, setError] = useState("");
  const [createName, setCreateName] = useState("主持人");
  const [joinName, setJoinName] = useState("");
  const [joinCode, setJoinCode] = useState("");
  const [chatText, setChatText] = useState("");
  const [rulesDraft, setRulesDraft] = useState<RulesConfig | null>(null);
  const [targetDrafts, setTargetDrafts] = useState<Record<string, string>>({});
  const [witchSave, setWitchSave] = useState(false);
  const [witchPoison, setWitchPoison] = useState("");
  const [now, setNow] = useState(Date.now());
  const socketRef = useRef<Socket | null>(null);

  useEffect(() => {
    const timer = window.setInterval(() => setNow(Date.now()), 1000);
    return () => window.clearInterval(timer);
  }, []);

  useEffect(() => {
    if (!session) {
      setSnapshot(null);
      return;
    }

    api<RoomSnapshot>(`/api/rooms/${session.roomCode}?playerId=${session.playerId}`)
      .then((nextSnapshot) => {
        setSnapshot(nextSnapshot);
        setRulesDraft(nextSnapshot.config);
      })
      .catch((nextError) => {
        setError(nextError instanceof Error ? nextError.message : "获取房间失败");
      });
  }, [session]);

  useEffect(() => {
    if (!session) {
      socketRef.current?.disconnect();
      socketRef.current = null;
      return;
    }

    const socket = io(import.meta.env.VITE_SOCKET_URL ?? window.location.origin, {
      path: "/socket.io",
      transports: ["websocket"]
    });

    socket.on("connect", () => {
      socket.emit("room:subscribe", session);
    });
    socket.on("room:snapshot", (nextSnapshot: RoomSnapshot) => {
      setSnapshot(nextSnapshot);
      setRulesDraft(nextSnapshot.config);
      setError("");
    });
    socket.on("room:error", (message: string) => {
      setError(message);
    });

    socketRef.current = socket;
    return () => {
      socket.disconnect();
      if (socketRef.current === socket) {
        socketRef.current = null;
      }
    };
  }, [session?.playerId, session?.roomCode]);

  const aliveTargets = useMemo(() => {
    const players = snapshot?.publicGame?.players ?? [];
    const selfSeat = snapshot?.privateView?.seat;
    const wolfMates = new Set(snapshot?.privateView?.wolfMates ?? []);
    return players
      .filter((player) => player.alive && player.seat !== selfSeat)
      .filter((player) => !wolfMates.has(player.seat))
      .map((player) => ({ value: String(player.seat), label: `${player.seat} 号位 ${player.displayName}` }));
  }, [snapshot]);

  const phaseTitle = snapshot?.publicGame
    ? snapshot.publicGame.phase === "SheriffElection"
      ? "警长竞选"
      : snapshot.publicGame.phase === "NightAction"
        ? `第 ${snapshot.publicGame.night} 夜`
        : snapshot.publicGame.phase === "DayDiscussion"
          ? `第 ${snapshot.publicGame.day} 天讨论`
          : snapshot.publicGame.phase === "DayVote"
            ? `第 ${snapshot.publicGame.day} 天放逐`
            : snapshot.publicGame.phase === "ResolveDeaths"
              ? "死亡结算"
              : "游戏结束"
    : "大厅";

  async function createRoom() {
    try {
      const result = await api<{ roomCode: string; playerId: string; snapshot: RoomSnapshot }>("/api/rooms", {
        method: "POST",
        body: JSON.stringify({ nickname: createName })
      });
      const nextSession = { roomCode: result.roomCode, playerId: result.playerId };
      setSession(nextSession);
      setSnapshot(result.snapshot);
      saveSession(nextSession);
    } catch (nextError) {
      setError(nextError instanceof Error ? nextError.message : "创建房间失败");
    }
  }

  async function joinRoom() {
    try {
      const result = await api<{ roomCode: string; playerId: string; snapshot: RoomSnapshot }>(`/api/rooms/${joinCode}/join`, {
        method: "POST",
        body: JSON.stringify({ nickname: joinName })
      });
      const nextSession = { roomCode: result.roomCode, playerId: result.playerId };
      setSession(nextSession);
      setSnapshot(result.snapshot);
      saveSession(nextSession);
    } catch (nextError) {
      setError(nextError instanceof Error ? nextError.message : "加入房间失败");
    }
  }

  async function startGame() {
    if (!session) {
      return;
    }

    try {
      const nextSnapshot = await api<RoomSnapshot>(`/api/rooms/${session.roomCode}/start`, {
        method: "POST",
        body: JSON.stringify({ playerId: session.playerId })
      });
      setSnapshot(nextSnapshot);
    } catch (nextError) {
      setError(nextError instanceof Error ? nextError.message : "开局失败");
    }
  }

  async function updateRules() {
    if (!session || !rulesDraft) {
      return;
    }

    try {
      const nextSnapshot = await api<RoomSnapshot>(`/api/rooms/${session.roomCode}/rules`, {
        method: "POST",
        body: JSON.stringify({ playerId: session.playerId, config: rulesDraft })
      });
      setSnapshot(nextSnapshot);
    } catch (nextError) {
      setError(nextError instanceof Error ? nextError.message : "更新规则失败");
    }
  }

  function emitReady() {
    if (!socketRef.current || !session) {
      return;
    }
    socketRef.current.emit("player:ready", session);
  }

  function emitChat() {
    if (!socketRef.current || !session || !chatText.trim()) {
      return;
    }
    socketRef.current.emit("chat:send", { ...session, text: chatText.trim() });
    setChatText("");
  }

  function emitSeatToggle(seat: number, kind: "human" | "ai_reserved") {
    if (!socketRef.current || !session) {
      return;
    }
    socketRef.current.emit("host:setSeatKind", { ...session, seat, kind });
  }

  function emitAction(action: object) {
    if (!socketRef.current || !session) {
      return;
    }
    socketRef.current.emit("action:submit", { ...session, action });
  }

  function leaveRoom() {
    saveSession(null);
    setSession(null);
    setSnapshot(null);
    setError("");
    socketRef.current?.disconnect();
    socketRef.current = null;
  }

  function renderAction(action: AllowedAction) {
    const value = targetDrafts[action.kind] ?? "";
    const options = action.kind === "guard_protect" ? snapshot?.publicGame?.players.filter((player) => player.alive).map((player) => ({
      value: String(player.seat),
      label: `${player.seat} 号位 ${player.displayName}`
    })) ?? [] : aliveTargets;

    if (action.kind === "witch_brew") {
      return (
        <form
          key={action.kind}
          className="action-form"
          onSubmit={(event) => {
            event.preventDefault();
            emitAction({
              type: "witch_brew",
              saveTarget: witchSave,
              poisonTarget: witchPoison ? Number(witchPoison) : null
            });
          }}
        >
          <div className="action-title">{action.label}</div>
          <label className="checkbox-line">
            <input type="checkbox" checked={witchSave} onChange={(event) => setWitchSave(event.target.checked)} />
            使用解药
          </label>
          <select value={witchPoison} onChange={(event) => setWitchPoison(event.target.value)}>
            <option value="">不使用毒药</option>
            {aliveTargets.map((item) => (
              <option key={item.value} value={item.value}>
                {item.label}
              </option>
            ))}
          </select>
          <button type="submit">提交女巫操作</button>
        </form>
      );
    }

    const type = action.kind;
    return (
      <form
        key={action.kind}
        className="action-form"
        onSubmit={(event) => {
          event.preventDefault();
          emitAction({
            type,
            targetSeat: value ? Number(value) : null
          });
        }}
      >
        <div className="action-title">{action.label}</div>
        <select
          value={value}
          onChange={(event) => setTargetDrafts((current) => ({ ...current, [action.kind]: event.target.value }))}
        >
          <option value="">跳过 / 弃权</option>
          {options.map((item) => (
            <option key={item.value} value={item.value}>
              {item.label}
            </option>
          ))}
        </select>
        <button type="submit">提交</button>
      </form>
    );
  }

  if (!session || !snapshot) {
    return (
      <main className="landing">
        <section className="poster">
          <div className="poster-mark">Mirror Hidden</div>
          <h1>镜隐迷踪 控制台</h1>
          <p>12 人固定板子，游客房间码联机，真人与预留 AI 座位同场，状态与私密信息全部由服务端裁切。</p>
          <div className="poster-grid">
            <span>固定 12 座</span>
            <span>警长竞选</span>
            <span>夜间结算</span>
            <span>断线重连</span>
          </div>
        </section>

        <section className="entry-shell">
          <div className="entry-panel">
            <h2>创建房间</h2>
            <input value={createName} onChange={(event) => setCreateName(event.target.value)} placeholder="你的昵称" />
            <button onClick={createRoom}>创建 12 人房</button>
          </div>
          <div className="entry-panel">
            <h2>加入房间</h2>
            <input value={joinCode} onChange={(event) => setJoinCode(event.target.value.toUpperCase())} placeholder="房间码" />
            <input value={joinName} onChange={(event) => setJoinName(event.target.value)} placeholder="你的昵称" />
            <button onClick={joinRoom}>加入房间</button>
          </div>
          {error ? <div className="error-banner">{error}</div> : null}
        </section>
      </main>
    );
  }

  return (
    <main className="dashboard">
      <header className="topbar">
        <div>
          <div className="eyebrow">12 人镜隐迷踪首版</div>
          <h1>房间 {snapshot.roomCode}</h1>
        </div>
        <div className="topbar-actions">
          <div className="phase-chip">{phaseTitle}</div>
          <div className="timer-chip">{countdownText(snapshot.publicGame?.phaseEndsAt ?? null, now)}</div>
          <button className="ghost-button" onClick={leaveRoom}>
            退出房间
          </button>
        </div>
      </header>

      {error ? <div className="error-banner">{error}</div> : null}

      <section className="arena">
        <aside className="seat-column">
          <div className="section-head">
            <span>12 座位阵列</span>
            <span>{snapshot.status === "lobby" ? "大厅配置中" : "对局进行中"}</span>
          </div>
          <div className="seat-grid">
            {snapshot.seats.map((seat) => (
              <div
                key={seat.seat}
                className={[
                  "seat-tile",
                  seat.occupied ? "occupied" : "empty",
                  seat.isHost ? "host" : "",
                  snapshot.publicGame?.sheriffSeat === seat.seat ? "sheriff" : "",
                  snapshot.privateView?.seat === seat.seat ? "self" : ""
                ].join(" ")}
              >
                <div className="seat-number">{String(seat.seat).padStart(2, "0")}</div>
                <div className="seat-name">{seatLabel(seat)}</div>
                <div className="seat-meta">
                  <span>{seat.kind === "ai_reserved" ? "AI" : seat.occupied ? "真人" : "待加入"}</span>
                  <span>{seat.ready ? "已准备" : seat.occupied ? "未准备" : ""}</span>
                </div>
                {snapshot.you?.isHost && snapshot.status === "lobby" && !seat.occupied && !seat.isHost ? (
                  <button className="tiny-button" onClick={() => emitSeatToggle(seat.seat, "ai_reserved")}>
                    设为 AI
                  </button>
                ) : null}
                {snapshot.you?.isHost && snapshot.status === "lobby" && seat.kind === "ai_reserved" ? (
                  <button className="tiny-button" onClick={() => emitSeatToggle(seat.seat, "human")}>
                    改回真人
                  </button>
                ) : null}
              </div>
            ))}
          </div>
        </aside>

        <section className="stage-column">
          <div className="stage-panel">
            <div className="section-head">
              <span>主持台</span>
              <span>{snapshot.publicGame?.winner ? (snapshot.publicGame.winner === "town" ? "好人胜" : "狼人胜") : "进行中"}</span>
            </div>
            <div className="event-feed">
              {(snapshot.publicGame?.recentEvents ?? []).map((entry) => (
                <div key={entry.id} className="event-line">
                  <span>{new Date(entry.createdAt).toLocaleTimeString()}</span>
                  <p>{entry.text}</p>
                </div>
              ))}
            </div>
          </div>

          <div className="chat-panel">
            <div className="section-head">
              <span>公共频道</span>
              <span>文字房间</span>
            </div>
            <div className="chat-feed">
              {snapshot.visibleMessages.map((message) => (
                <div key={message.id} className={`chat-line ${message.channel}`}>
                  <strong>{message.authorName}</strong>
                  <span>{message.text}</span>
                </div>
              ))}
            </div>
            <div className="chat-composer">
              <input
                value={chatText}
                onChange={(event) => setChatText(event.target.value)}
                placeholder="白天讨论时在这里发言"
              />
              <button onClick={emitChat}>发送</button>
            </div>
          </div>
        </section>

        <aside className="control-column">
          <div className="panel-title">私密面板</div>
          {snapshot.privateView ? (
            <div className="identity-strip">
              <span>你是</span>
              <strong>{snapshot.privateView.role ? roleDisplayMap[snapshot.privateView.role] : "未开局"}</strong>
              <small>{snapshot.privateView.alignment === "wolf" ? "狼人阵营" : "好人阵营"}</small>
            </div>
          ) : null}

          {snapshot.privateView?.wolfMates.length ? (
            <div className="wolf-line">狼队同伴：{snapshot.privateView.wolfMates.map((seat) => `${seat} 号位`).join(" / ")}</div>
          ) : null}

          {snapshot.status === "lobby" && snapshot.you?.isHost && rulesDraft ? (
            <div className="rules-panel">
              <div className="section-head">
                <span>房间规则</span>
                <span>仅限房主</span>
              </div>
              <label>
                白天讨论秒数
                <input
                  type="number"
                  value={rulesDraft.discussionSeconds}
                  onChange={(event) =>
                    setRulesDraft((current) => current && { ...current, discussionSeconds: Number(event.target.value) })
                  }
                />
              </label>
              <label>
                投票秒数
                <input
                  type="number"
                  value={rulesDraft.voteSeconds}
                  onChange={(event) => setRulesDraft((current) => current && { ...current, voteSeconds: Number(event.target.value) })}
                />
              </label>
              <label>
                夜晚秒数
                <input
                  type="number"
                  value={rulesDraft.nightSeconds}
                  onChange={(event) => setRulesDraft((current) => current && { ...current, nightSeconds: Number(event.target.value) })}
                />
              </label>
              <label className="checkbox-line">
                <input
                  type="checkbox"
                  checked={rulesDraft.deadCanSpeak}
                  onChange={(event) => setRulesDraft((current) => current && { ...current, deadCanSpeak: event.target.checked })}
                />
                死亡后允许发言
              </label>
              <label className="checkbox-line">
                <input
                  type="checkbox"
                  checked={rulesDraft.witchCanSelfSaveFirstNight}
                  onChange={(event) =>
                    setRulesDraft((current) => current && { ...current, witchCanSelfSaveFirstNight: event.target.checked })
                  }
                />
                首夜允许女巫自救
              </label>
              <div className="inline-actions">
                <button onClick={updateRules}>保存规则</button>
                <button onClick={startGame}>开始对局</button>
              </div>
            </div>
          ) : null}

          {snapshot.status === "lobby" && snapshot.privateView?.role == null ? (
            <button className="ready-button" onClick={emitReady}>
              {snapshot.seats.find((seat) => seat.playerId === snapshot.you?.playerId)?.ready ? "取消准备" : "我已准备"}
            </button>
          ) : null}

          {snapshot.privateView?.allowedActions.length ? (
            <div className="action-stack">
              <div className="section-head">
                <span>当前可执行操作</span>
                <span>{phaseTitle}</span>
              </div>
              {snapshot.privateView.allowedActions.map(renderAction)}
            </div>
          ) : null}

          <div className="private-log">
            <div className="section-head">
              <span>私密日志</span>
              <span>仅你可见</span>
            </div>
            {(snapshot.privateView?.privateLog ?? []).map((entry) => (
              <div key={entry.id} className="private-line">
                <span>{new Date(entry.createdAt).toLocaleTimeString()}</span>
                <p>{entry.text}</p>
              </div>
            ))}
          </div>
        </aside>
      </section>
    </main>
  );
}

