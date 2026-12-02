import { ActorRole } from "../common/utils/jwt";

export function room(role: ActorRole, id: string): string {
  return `${role}:${id}`;
}

// Joined by every connected user socket. Any approved partner can show up in any user's
// Discover feed, so partner online/offline changes broadcast here instead of to one subscriber.
export const USERS_ROOM = "broadcast:users";
