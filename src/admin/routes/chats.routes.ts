import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { listChatConversations, getChatMessages } from "../controllers/chats.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/chats:
 *   get:
 *     summary: List chat conversations
 *     description: Lists user-partner chat conversations with pagination, optionally filtered to one user or one partner or searched by user/partner name, for the admin panel's chat history screen.
 *     tags: [Admin Chats]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 20 }
 *         description: Number of conversations per page, capped at 100.
 *       - in: query
 *         name: userId
 *         schema: { type: string }
 *         description: MongoDB ObjectId of a user; restricts results to conversations with this user.
 *       - in: query
 *         name: partnerId
 *         schema: { type: string }
 *         description: MongoDB ObjectId of a partner; restricts results to conversations with this partner.
 *       - in: query
 *         name: search
 *         schema: { type: string }
 *         description: Case-insensitive text matched against the user's name or the partner's name; returns conversations involving a matching user or a matching partner.
 *     responses:
 *       200:
 *         description: Paginated list of conversations, each with the user and partner involved and the last message
 *       400:
 *         description: Invalid userId or partnerId
 */
router.get("/chats", asyncHandler(listChatConversations));

/**
 * @openapi
 * /admin/chats/{conversationId}/messages:
 *   get:
 *     summary: Get messages in a conversation
 *     description: Fetches the message history for a single user-partner conversation, newest page first but messages within the page in chronological order, for the admin panel's chat detail screen.
 *     tags: [Admin Chats]
 *     parameters:
 *       - in: path
 *         name: conversationId
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the conversation.
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number to return, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 30 }
 *         description: Number of messages per page, capped at 100.
 *     responses:
 *       200:
 *         description: Conversation details with the user, partner, and a page of messages
 *       400:
 *         description: Invalid conversation id
 *       404:
 *         description: Conversation not found
 */
router.get("/chats/:conversationId/messages", asyncHandler(getChatMessages));

export default router;
