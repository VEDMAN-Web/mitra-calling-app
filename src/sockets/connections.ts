// NOTE: in-memory socket counts. Assumes one backend process (PM2 single instance).
import { ActorRole } from "../common/utils/jwt";
import { room } from "./rooms";

const socketCounts = new Map<string, number>();

export function addConnection(role: ActorRole, id: string): void {
  const key = room(role, id);
  socketCounts.set(key, (socketCounts.get(key) ?? 0) + 1);
}

// Returns how many sockets this actor still has open.
export function removeConnection(role: ActorRole, id: string): number {
  const key = room(role, id);
  const remaining = Math.max(0, (socketCounts.get(key) ?? 0) - 1);
  if (remaining === 0) {
    socketCounts.delete(key);
  } else {
    socketCounts.set(key, remaining);
  }
  return remaining;
}

export function isConnected(role: ActorRole, id: string): boolean {
  return (socketCounts.get(room(role, id)) ?? 0) > 0;
}

// Ids of actors that currently have at least one open socket.
export function connectedIds(role: ActorRole): string[] {
  const prefix = `${role}:`;
  return [...socketCounts.keys()].filter((key) => key.startsWith(prefix)).map((key) => key.slice(prefix.length));
}
