import { Request, Response } from "express";
import { Types } from "mongoose";
import { User, IUser } from "../../models/User";
import { HttpError } from "../../common/utils/HttpError";
import { toAbsoluteMediaUrl } from "../../config/upload";

const PARTNER_USER_FIELDS = "name avatarUrl imageUrl bio age";

function toPartnerUser(u: IUser) {
  return {
    id: String(u._id),
    name: u.name,
    avatarUrl: toAbsoluteMediaUrl(u.avatarUrl || u.imageUrl) ?? null,
    bio: u.bio ?? null,
    age: u.age ?? null,
  };
}

export async function listUsers(req: Request, res: Response) {
  const page = Math.max(1, Number(req.query.page) || 1);
  const limit = Math.min(100, Number(req.query.limit) || 20);
  const { search } = req.query as Record<string, string | undefined>;

  const filter: Record<string, unknown> = {};
  if (search) {
    filter.name = new RegExp(search, "i");
  }

  const [users, total] = await Promise.all([
    User.find(filter)
      .select(PARTNER_USER_FIELDS)
      .sort({ createdAt: -1 })
      .skip((page - 1) * limit)
      .limit(limit),
    User.countDocuments(filter),
  ]);

  res.json({ page, limit, total, users: users.map(toPartnerUser) });
}

export async function getUser(req: Request, res: Response) {
  const id = String(req.params.id);
  if (!Types.ObjectId.isValid(id)) throw new HttpError(400, "Invalid user id");

  const user = await User.findById(id).select(PARTNER_USER_FIELDS);
  if (!user) throw new HttpError(404, "User not found");

  res.json({ user: toPartnerUser(user) });
}
