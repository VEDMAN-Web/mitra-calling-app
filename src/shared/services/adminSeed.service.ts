import { Admin } from "../../models/Admin";
import { hashPassword } from "../../common/utils/password";

// One-time migration from env-based admin creds to the Admin collection: if no admin
// exists yet for ADMIN_EMAIL, create one from ADMIN_EMAIL/ADMIN_PASSWORD so existing
// deployments keep working without a manual seed step.
export async function seedAdminFromEnv(): Promise<void> {
  const email = process.env.ADMIN_EMAIL?.toLowerCase().trim();
  const password = process.env.ADMIN_PASSWORD;
  if (!email || !password) return;

  const existing = await Admin.findOne({ email });
  if (existing) return;

  await Admin.create({ email, password: await hashPassword(password) });
  console.log(`Admin: seeded initial admin account for ${email}`);
}
