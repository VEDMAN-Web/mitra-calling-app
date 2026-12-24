import { Server as HttpServer } from "http";
import { Server, Socket } from "socket.io";
import { verifyToken, ActorRole } from "../common/utils/jwt";
import { postMessage } from "../shared/services/chat.service";
import { HttpError } from "../common/utils/HttpError";
import { room, USERS_ROOM } from "./rooms";
import { registerCallHandlers } from "./calls.socket";
import { addConnection, removeConnection } from "./connections";
import { onActorConnected, onActorLostConnection } from "../shared/services/call.service";
import { partnerConnected, partnerDisconnected } from "../shared/services/presence.service";
import { isBlocked, isBlockedByUser } from "../shared/services/block.service";
import { pushNewChatMessage } from "../shared/services/notification.service";
import { Conversation } from "../models/Conversation";

let io: Server | undefined;

export function initChatSocket(httpServer: HttpServer): Server {
  io = new Server(httpServer, {
    cors: { origin: "*" },
  });

  io.use((socket, next) => {
    try {
      const token = (socket.handshake.auth?.token ?? socket.handshake.query?.token) as string | undefined;
      if (!token) throw new Error("Missing auth token");
      const payload = verifyToken(token);
      socket.data.actor = { id: payload.sub, role: payload.role };
      next();
    } catch {
      next(new Error("Authentication failed"));
    }
  });

  io.on("connection", (socket: Socket) => {
    const actor: { id: string; role: ActorRole } = socket.data.actor;
    console.log(`Socket: ${actor.role} ${actor.id} connected (socket ${socket.id})`);
    socket.join(room(actor.role, actor.id));
    if (actor.role === "user") socket.join(USERS_ROOM);
    addConnection(actor.role, actor.id);
    onActorConnected(actor.role, actor.id);
    if (actor.role === "partner") void partnerConnected(actor.id);

    socket.on("disconnect", () => {
      const remaining = removeConnection(actor.role, actor.id);
      if (remaining > 0) return;
      if (actor.role === "partner") void partnerDisconnected(actor.id);
      void onActorLostConnection(io!, actor.role, actor.id);
    });

    socket.on(
      "message:send",
      async (
        payload: { conversationId?: string; text?: string },
        ack?: (response: { error?: string; message?: unknown }) => void
      ) => {
        try {
          const { conversationId, text } = payload || {};
          if (!conversationId || !text) throw new HttpError(400, "conversationId and text are required");

          if (actor.role === "user") {
            const conv = await Conversation.findById(conversationId).select("partnerId");
            if (conv && (await isBlocked(String(conv.partnerId), actor.id))) {
              throw new HttpError(403, "Message could not be delivered");
            }
          } else if (actor.role === "partner") {
            const conv = await Conversation.findById(conversationId).select("userId");
            if (conv && (await isBlockedByUser(actor.id, String(conv.userId)))) {
              throw new HttpError(403, "Message could not be delivered");
            }
          }

          const { conversation, message } = await postMessage(
            conversationId,
            actor as { id: string; role: "user" | "partner" },
            text
          );

          io!.to(room("user", String(conversation.userId))).emit("message:new", {
            conversationId: String(conversation._id),
            message,
          });
          io!.to(room("partner", String(conversation.partnerId))).emit("message:new", {
            conversationId: String(conversation._id),
            message,
          });
          void pushNewChatMessage(
            String(conversation.userId),
            String(conversation.partnerId),
            String(conversation._id),
            actor.role as "user" | "partner",
            message.text ?? "",
            String(message._id)
          );

          ack?.({ message });
        } catch (err) {
          const errorMessage = err instanceof HttpError ? err.message : "Failed to send message";
          ack?.({ error: errorMessage });
        }
      }
    );

    registerCallHandlers(io!, socket, actor);
  });

  return io;
}

export function emitToActor(role: ActorRole, id: string, event: string, payload: unknown): void {
  if (!io) return;
  io.to(room(role, id)).emit(event, payload);
}

export function broadcastNewMessage(userId: string, partnerId: string, conversationId: string, message: unknown) {
  if (!io) return;
  io.to(room("user", userId)).emit("message:new", { conversationId, message });
  io.to(room("partner", partnerId)).emit("message:new", { conversationId, message });
}

// Tells every connected user app that a partner's online/offline status changed.
export function broadcastPartnerStatus(partnerId: string, status: "online" | "offline", at: Date): void {
  if (!io) return;
  io.to(USERS_ROOM).emit("partner:status_changed", { partnerId, status, timestamp: at.toISOString() });
}
