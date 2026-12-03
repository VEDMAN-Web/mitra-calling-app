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
 *     description: Fetches a single diamond package, used by the admin panel's edit screen to pre-fill the form.
 *     tags: [Admin Diamond Packages]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the diamond package.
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
 *               id: { type: string, example: "extra_value", description: "Unique package identifier; rejected with 409 if already in use." }
 *               diamonds: { type: number, description: "Number of diamonds the user receives for purchasing this package." }
 *               label: { type: string, description: "Display label shown to users on the purchase screen." }
 *               priceInr: { type: number, description: "Price in Indian Rupees charged for this package." }
 *               bestValue: { type: boolean, description: "When true, highlights this package as the best value option in the user app." }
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
 *         description: MongoDB ObjectId of the diamond package to update.
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               id: { type: string, description: "New unique identifier for this package, if changing it; rejected with 409 if already in use." }
 *               diamonds: { type: number, description: "New diamond count for this package." }
 *               label: { type: string, description: "New display label shown to users on the purchase screen." }
 *               priceInr: { type: number, description: "New price in Indian Rupees." }
 *               bestValue: { type: boolean, description: "Highlight/un-highlight this package as the best value option." }
 *               vipUnlock: { type: boolean, description: "Purchasing this package permanently sets the user's isVipUnlock to true" }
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
 *     description: Permanently removes a package so it's no longer offered on the "Get more diamonds" screen. Does not affect diamonds users already purchased with it.
 *     tags: [Admin Diamond Packages]
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: string }
 *         description: MongoDB ObjectId of the diamond package to delete.
 *     responses:
 *       200:
 *         description: Diamond package deleted
 *       404:
 *         description: Diamond package not found
 */
router.delete("/diamond-packages/:id", asyncHandler(deleteDiamondPackage));

export default router;
