import { Router } from "express";
import { requireUserAuth } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import {
  listDiscoverFeed,
  getDiscoverProfile,
  listReelsFeed,
  markPartnerVideoWatched,
  toggleFavorite,
  listFavorites,
  sayHello,
} from "../controllers/discover.controller";

const router = Router();
router.use(requireUserAuth);

/**
 * @openapi
 * /discover:
 *   get:
 *     summary: List discover feed (approved partner profile cards)
 *     description: Returns a batch of approved partners for the single home/Discover screen, with partners who are online right now first (shuffled among themselves), followed by offline partners (also shuffled). Every call reshuffles each group. Partners that are not yet approved never appear here. Partners are never archived after their videos are watched — call videos loop from the first entry for both real and non-real partners. Each card includes isOnCall so the app can show "On a call" while she's on a real call.
 *     tags: [Discover]
 *     parameters:
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 10 }
 *         description: Batch size to return
 *     responses:
 *       200:
 *         description: A randomly shuffled batch of discover profiles
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 limit: { type: integer }
 *                 profiles: { type: array, items: { type: object } }
 */
router.get("/", asyncHandler(listDiscoverFeed));

/**
 * @openapi
 * /discover/{partnerId}/videos/watched:
 *   post:
 *     summary: Mark one of a partner's reels as watched
 *     description: Records that the current user has watched a reel (identified by its reelUrl from GET /discover/reels). Call this once the reel plays/finishes so it won't repeat. Video calls via Agora Cloud Player mark videos as watched automatically on the backend.
 *     tags: [Discover]
 *     parameters:
 *       - in: path
 *         name: partnerId
 *         required: true
 *         schema: { type: string }
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [url]
 *             properties:
 *               url: { type: string, description: "The reelUrl returned by GET /discover/reels" }
 *     responses:
 *       200:
 *         description: Marked as watched
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 success: { type: boolean }
 *       400:
 *         description: Invalid partner id, missing url, or url does not belong to this partner
 *       404:
 *         description: Partner not found
 */
router.post("/:partnerId/videos/watched", asyncHandler(markPartnerVideoWatched));

/**
 * @openapi
 * /discover/{partnerId}/favorite:
 *   post:
 *     summary: Toggle the heart icon on a discover card
 *     description: Adds or removes the given partner from the current user's favorites, flipping whatever the current state is, and returns the new state.
 *     tags: [Discover]
 *     parameters:
 *       - in: path
 *         name: partnerId
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: New favorite state
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 isFavorited: { type: boolean }
 */
router.post("/:partnerId/favorite", asyncHandler(toggleFavorite));

/**
 * @openapi
 * /discover/favorites:
 *   get:
 *     summary: List my favorited partners (paginated)
 *     description: Returns a paginated list of the partners the current user has favorited, most recently favorited first.
 *     tags: [Discover]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 10 }
 *     responses:
 *       200:
 *         description: A page of favorited partner profiles
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 page: { type: integer }
 *                 limit: { type: integer }
 *                 total: { type: integer, description: "Total number of favorited partners" }
 *                 profiles:
 *                   type: array
 *                   items:
 *                     type: object
 *                     properties:
 *                       id: { type: string }
 *                       name: { type: string }
 *                       age: { type: number }
 *                       bio: { type: string }
 *                       selfieImageUrl: { type: string }
 *                       languages: { type: array, items: { type: string } }
 *                       isOnline: { type: boolean }
 *                       isReal: { type: boolean }
 *                       isOnCall: { type: boolean }
 *                       isFavorited: { type: boolean }
 */
router.get("/favorites", asyncHandler(listFavorites));

/**
 * @openapi
 * /discover/reels:
 *   get:
 *     summary: Get a scrollable feed of partner reels (Instagram/TikTok-style)
 *     description: Returns an interleaved page of short reels across approved partners, plus `page`, `limit`, `total`, `totalPages`, and `hasMore`. When `page` is supplied, ordering is deterministic per user (or `seed`) so callers can shuffle page numbers 1..totalPages without duplicates; when omitted, returns a fresh random batch. Call POST /discover/{partnerId}/videos/watched with the returned reelUrl once a reel finishes playing so it won't repeat.
 *     tags: [Discover]
 *     parameters:
 *       - in: query
 *         name: page
 *         schema: { type: integer, default: 1 }
 *         description: 1-based page number (supports shuffling across 1..totalPages)
 *       - in: query
 *         name: limit
 *         schema: { type: integer, default: 10, maximum: 50 }
 *         description: Max number of reels per page
 *       - in: query
 *         name: seed
 *         schema: { type: string }
 *         description: Optional session shuffle seed to keep page ordering consistent within one scroll session
 *     responses:
 *       200:
 *         description: A page of interleaved reels
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 page: { type: integer }
 *                 limit: { type: integer }
 *                 total: { type: integer }
 *                 totalPages: { type: integer }
 *                 hasMore: { type: boolean }
 *                 reels:
 *                   type: array
 *                   items:
 *                     type: object
 *                     properties:
 *                       partnerId: { type: string }
 *                       name: { type: string }
 *                       age: { type: number }
 *                       avatarUrl: { type: string }
 *                       reelUrl: { type: string, description: "Pass this to POST /discover/{partnerId}/videos/watched" }
 *                       reelIndex: { type: integer, description: "Index of this url within the partner's reels array" }
 *                       isFavorited: { type: boolean }
 */
router.get("/reels", asyncHandler(listReelsFeed));

/**
 * @openapi
 * /discover/{id}:
 *   get:
 *     summary: Get full details of a single discover profile
 *     description: Returns the full profile for one approved partner, for the profile detail screen.
 *     tags: [Discover]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Full partner profile
 *       400:
 *         description: Invalid partner id
 *       404:
 *         description: Partner not found (or not approved)
 */
router.get("/:id", asyncHandler(getDiscoverProfile));

/**
 * @openapi
 * /discover/{partnerId}/say-hello:
 *   post:
 *     summary: Tap "Say hello" on a discover card - starts/continues a conversation
 *     description: Creates a conversation with the partner if one doesn't exist yet (otherwise reuses it) and posts a greeting message into it. Guest accounts must log in properly first.
 *     tags: [Discover]
 *     parameters:
 *       - in: path
 *         name: partnerId
 *         required: true
 *         schema: { type: string }
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               message: { type: string, description: "Optional custom greeting, defaults to a friendly hello" }
 *     responses:
 *       201:
 *         description: Conversation started/continued with the greeting message
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 conversationId: { type: string }
 *                 message: { $ref: '#/components/schemas/Message' }
 *       403:
 *         description: Guest accounts must log in to say hello
 */
router.post("/:partnerId/say-hello", asyncHandler(sayHello));

export default router;
