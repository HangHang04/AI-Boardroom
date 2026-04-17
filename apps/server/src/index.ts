import Fastify from "fastify";
import cors from "@fastify/cors";
import { Server as SocketIOServer } from "socket.io";
import { RoomManager } from "./room-manager";

const fastify = Fastify({ logger: false });
const roomManager = new RoomManager();

await fastify.register(cors, {
  origin: true,
  credentials: true
});

fastify.post("/api/rooms", async (request) => {
  return roomManager.createRoom((request.body ?? {}) as { nickname: string });
});

fastify.post("/api/rooms/:code/join", async (request) => {
  const params = request.params as { code: string };
  return roomManager.joinRoom(params.code, (request.body ?? {}) as { nickname: string });
});

fastify.get("/api/rooms/:code", async (request) => {
  const params = request.params as { code: string };
  const query = request.query as { playerId?: string };
  return roomManager.getSnapshot(params.code, query.playerId ?? null);
});

fastify.post("/api/rooms/:code/start", async (request) => {
  const params = request.params as { code: string };
  return roomManager.startGame(params.code, request.body ?? {});
});

fastify.post("/api/rooms/:code/rules", async (request) => {
  const params = request.params as { code: string };
  return roomManager.updateRules(params.code, request.body ?? {});
});

fastify.listen({ port: 3001, host: "0.0.0.0" }).then(() => {
  const io = new SocketIOServer(fastify.server, {
    cors: { origin: "*" }
  });

  roomManager.attachRealtime(
    (socketId, eventName, payload) => {
      io.to(socketId).emit(eventName, payload);
    },
    (socketId) => {
      const socket = io.sockets.sockets.get(socketId);
      socket?.disconnect(true);
    }
  );

  io.on("connection", (socket) => {
    socket.on("room:subscribe", (payload: { roomCode: string; playerId: string }) => {
      try {
        const snapshot = roomManager.connectSocket({
          roomCode: payload.roomCode,
          playerId: payload.playerId,
          socketId: socket.id
        });
        socket.emit("room:snapshot", snapshot);
      } catch (error) {
        socket.emit("room:error", error instanceof Error ? error.message : "订阅房间失败");
      }
    });

    socket.on("player:ready", (payload: { roomCode: string; playerId: string }) => {
      try {
        roomManager.toggleReady(payload.roomCode, payload.playerId);
      } catch (error) {
        socket.emit("room:error", error instanceof Error ? error.message : "切换准备失败");
      }
    });

    socket.on("chat:send", (payload) => {
      try {
        roomManager.sendChat(payload.roomCode, payload);
      } catch (error) {
        socket.emit("room:error", error instanceof Error ? error.message : "发送消息失败");
      }
    });

    socket.on("action:submit", (payload) => {
      try {
        roomManager.submitAction(payload.roomCode, payload);
      } catch (error) {
        socket.emit("room:error", error instanceof Error ? error.message : "提交行动失败");
      }
    });

    socket.on("host:setSeatKind", (payload) => {
      try {
        roomManager.toggleSeatKind(payload.roomCode, payload);
      } catch (error) {
        socket.emit("room:error", error instanceof Error ? error.message : "更新座位失败");
      }
    });

    socket.on("disconnect", () => {
      roomManager.disconnectSocket(socket.id);
    });
  });
});
