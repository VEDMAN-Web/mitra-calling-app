import { Request, Response } from "express";
import { Types } from "mongoose";
import { DiamondPackage } from "../../models/DiamondPackage";
import { HttpError } from "../../common/utils/HttpError";

export async function listDiamondPackages(_req: Request, res: Response) {
  const packages = await DiamondPackage.find().sort({ createdAt: 1 });
  res.json({ packages });
}

export async function getDiamondPackage(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid package id");

  const pack = await DiamondPackage.findById(id);
  if (!pack) throw new HttpError(404, "Diamond package not found");

  res.json({ package: pack });
}

export async function createDiamondPackage(req: Request, res: Response) {
  const { id, diamonds, label, priceInr, bestValue, vipUnlock } = req.body as {
    id?: string;
    diamonds?: number | string;
    label?: string;
    priceInr?: number | string;
    bestValue?: boolean;
    vipUnlock?: boolean;
  };
  if (!id || !label || diamonds === undefined || priceInr === undefined) {
    throw new HttpError(400, "id, diamonds, label and priceInr are required");
  }

  let pack;
  try {
    pack = await DiamondPackage.create({
      id,
      label,
      diamonds: Number(diamonds),
      priceInr: Number(priceInr),
      ...(bestValue !== undefined && { bestValue: !!bestValue }),
      ...(vipUnlock !== undefined && { vipUnlock: !!vipUnlock }),
    });
  } catch (err) {
    if ((err as { code?: number }).code === 11000) {
      throw new HttpError(409, "Package id already in use");
    }
    throw err;
  }

  res.status(201).json({ package: pack });
}

export async function updateDiamondPackage(req: Request, res: Response) {
  const idParam = String(req.params.id);
  if (!Types.ObjectId.isValid(idParam)) throw new HttpError(400, "Invalid package id");

  const { id, diamonds, label, priceInr, bestValue, vipUnlock } = req.body as {
    id?: string;
    diamonds?: number | string;
    label?: string;
    priceInr?: number | string;
    bestValue?: boolean;
    vipUnlock?: boolean;
  };

  let pack;
  try {
    pack = await DiamondPackage.findByIdAndUpdate(
      idParam,
      {
        $set: {
          ...(id !== undefined && { id }),
          ...(label !== undefined && { label }),
          ...(diamonds !== undefined && { diamonds: Number(diamonds) }),
          ...(priceInr !== undefined && { priceInr: Number(priceInr) }),
          ...(bestValue !== undefined && { bestValue: !!bestValue }),
          ...(vipUnlock !== undefined && { vipUnlock: !!vipUnlock }),
        },
      },
      { new: true }
    );
  } catch (err) {
    if ((err as { code?: number }).code === 11000) {
      throw new HttpError(409, "Package id already in use");
    }
    throw err;
  }
  if (!pack) throw new HttpError(404, "Diamond package not found");

  res.json({ package: pack });
}

export async function deleteDiamondPackage(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid package id");

  const pack = await DiamondPackage.findByIdAndDelete(id);
  if (!pack) throw new HttpError(404, "Diamond package not found");

  res.json({ success: true });
}
