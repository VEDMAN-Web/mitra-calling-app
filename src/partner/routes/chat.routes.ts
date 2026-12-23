import { Router } from "express";
import { requirePartnerAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import { uploadChatImageDynamic } from "../../config/upload";
import { moderateAppUploads } from "../../common/middleware/moderateUploads";
import { listConversations, getMessages, sendChatImage } from "../../shared/controllers/chat.controller";

const router = Router();
router.use(requirePartnerAuth);

/**
 * @openapi
 * /partners/chats:
 *   get:
 *     summary: List my conversations (Partner Chats screen)
 *     description: Lists the authenticated partner's conversations with users, including each one's last message and unread count, most recently active first.
 *     tags: [Partner Chats]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 10 }
 *         description: Number of conversations per page.
 *     responses:
 *       200:
 *         description: Page of conversations with last message and unread count
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 page: { type: integer }
 *                 limit: { type: integer }
 *                 total: { type: integer }
 *                 conversations: { type: array, items: { type: object } }
 */
router.get("/chats", asyncHandler(listConversations));

/**
 * @openapi
 * /partners/chats/{conversationId}/messages:
 *   get:
 *     summary: Get messages in a conversation (also marks it as read)
 *     description: Returns a paginated page of messages in the conversation, oldest to newest, and marks it as read for the partner.
 *     tags: [Partner Chats]
 *     parameters:
 *       - in: path
 *         name: conversationId
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the conversation.
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: Page number, starting at 1.
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 30 }
 *         description: Number of messages per page.
 *     responses:
 *       200:
 *         description: Page of messages, oldest to newest
 *       400:
 *         description: Invalid conversation id
 *       403:
 *         description: Not a participant of this conversation
 *       404:
 *         description: Conversation not found
 */
router.get("/chats/:conversationId/messages", asyncHandler(getMessages));

/**
 * @openapi
 * /partners/chats/{conversationId}/messages/image:
 *   post:
 *     summary: Send an image message
 *     description: Uploads a single image (default max 3MB, configurable in Admin Settings) into the conversation and broadcasts it in real time to both sides.
 *     tags: [Partner Chats]
 *     parameters:
 *       - in: path
 *         name: conversationId
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the conversation.
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [image]
 *             properties:
 *               image: { type: string, format: binary, description: "One image (default up to 3MB)" }
 *     responses:
 *       201:
 *         description: Image message posted into the conversation
 *       400:
 *         description: image file is required, is not an image, or exceeds the configured MB limit
 *       403:
 *         description: Not a participant of this conversation
 *       404:
 *         description: Conversation not found
 */
router.post("/chats/:conversationId/messages/image", uploadChatImageDynamic, moderateAppUploads, asyncHandler(sendChatImage));

// Sending a text message is socket-only: emit "message:send" { conversationId, text } over Socket.io.
// Responding to and ending a call are socket-only too: emit "call:respond" { callId, accept } and
// "call:end" { callId }. There are no REST endpoints for any of these.

export default router;
