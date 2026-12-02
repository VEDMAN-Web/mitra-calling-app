import { Router } from "express";
import { requireAdmin } from "../../common/middleware/auth";
import { asyncHandler } from "../../common/utils/asyncHandler";
import {
  listDiamondPackages,
  getDiamondPackage,
  createDiamondPackage,
  updateDiamondPackage,
  deleteDiamondPackage,
} from "../controllers/diamondPackages.controller";

const router = Router();
router.use(requireAdmin);

/**
 * @openapi
 * /admin/diamond-packages:
 *   get:
 *     summary: List diamond packages
 *     description: Lists all diamond packages shown on the user app's "Get more diamonds" screen.
 *     tags: [Admin Diamond Packages]
 *     responses:
 *       200:
 *         description: All diamond packages
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 packages:
 *                   type: array
 *                   items: { $ref: '#/components/schemas/DiamondPackage' }
 */
router.get("/diamond-packages", asyncHandler(listDiamondPackages));

/**
 * @openapi
 * /admin/diamond-packages/{id}:
 *   get:
 *     summary: Get a diamond package by id
 *     tags: [Admin Diamond Packages]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Diamond package found
 *       404:
 *         description: Diamond package not found
 */
router.get("/diamond-packages/:id", asyncHandler(getDiamondPackage));

/**
 * @openapi
 * /admin/diamond-packages:
 *   post:
 *     summary: Create a diamond package
 *     description: Creates a new purchasable diamond package. id must be unique and is what the user app's purchase endpoint references as packageId.
 *     tags: [Admin Diamond Packages]
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [id, diamonds, label, priceInr]
 *             properties:
 *               id: { type: string, example: "extra_value" }
 *               diamonds: { type: number }
 *               label: { type: string }
 *               priceInr: { type: number }
 *               bestValue: { type: boolean }
 *               vipUnlock: { type: boolean, description: "Purchasing this package permanently sets the user's isVipUnlock to true" }
 *     responses:
 *       201:
 *         description: Diamond package created
 *       400:
 *         description: id, diamonds, label and priceInr are required
 *       409:
 *         description: Package id already in use
 */
router.post("/diamond-packages", asyncHandler(createDiamondPackage));

/**
 * @openapi
 * /admin/diamond-packages/{id}:
 *   patch:
 *     summary: Update a diamond package
 *     description: Updates one or more fields of a diamond package. Omitted fields are left unchanged.
 *     tags: [Admin Diamond Packages]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               id: { type: string }
 *               diamonds: { type: number }
 *               label: { type: string }
 *               priceInr: { type: number }
 *               bestValue: { type: boolean }
 *               vipUnlock: { type: boolean }
 *     responses:
 *       200:
 *         description: Updated diamond package
 *       404:
 *         description: Diamond package not found
 *       409:
 *         description: Package id already in use
 */
router.patch("/diamond-packages/:id", asyncHandler(updateDiamondPackage));

/**
 * @openapi
 * /admin/diamond-packages/{id}:
 *   delete:
 *     summary: Delete a diamond package
 *     tags: [Admin Diamond Packages]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Diamond package deleted
 *       404:
 *         description: Diamond package not found
 */
router.delete("/diamond-packages/:id", asyncHandler(deleteDiamondPackage));

export default router;
