import swaggerJsdoc from "swagger-jsdoc";
import { securitySchemes, schemas } from "../../swagger/components";
import { keepTag } from "../../swagger/filterByTag";

const routesDir = `${__dirname.replace(/\\/g, "/")}/../routes`;
const userRoutesDir = `${__dirname.replace(/\\/g, "/")}/../../user/routes`;

const spec = swaggerJsdoc({
  definition: {
    openapi: "3.0.3",
    info: {
      title: "Mitra Admin API",
      version: "1.0.0",
      description: `Backend API for Mitra admins: login, partner CRUD + verification review (approve/reject), and user CRUD. Log in with POST /auth/admin/login (credentials are stored, hashed, in the Admin collection - seeded on first run from the ADMIN_EMAIL/ADMIN_PASSWORD env vars) and use the returned JWT as a bearer token on the /admin/* endpoints below. Use /auth/admin/change-password to change the password while logged in, or /auth/admin/forgot-password/request, /verify-otp and /reset to reset it via an email OTP.`,
    },
    servers: [{ url: "/api" }],
    components: { securitySchemes, schemas },
    security: [{ bearerAuth: [] }],
  },
  apis: [
    `${userRoutesDir}/auth.routes.{ts,js}`,
    `${routesDir}/partners.routes.{ts,js}`,
    `${routesDir}/users.routes.{ts,js}`,
    `${routesDir}/withdrawals.routes.{ts,js}`,
    `${routesDir}/payoutAccounts.routes.{ts,js}`,
    `${routesDir}/diamondPackages.routes.{ts,js}`,
    `${routesDir}/callRates.routes.{ts,js}`,
    `${routesDir}/chats.routes.{ts,js}`,
    `${routesDir}/calls.routes.{ts,js}`,
    `${routesDir}/reports.routes.{ts,js}`,
    `${routesDir}/appLinks.routes.{ts,js}`,
    `${routesDir}/moderationSettings.routes.{ts,js}`,
    `${routesDir}/quickMessages.routes.{ts,js}`,
    `${routesDir}/uploadLimits.routes.{ts,js}`,
  ],
}) as any;

export default keepTag(spec, [
  "Admin",
  "Admin Partners",
  "Admin Users",
  "Admin Withdrawals",
  "Admin Payout Accounts",
  "Admin Diamond Packages",
  "Admin Call Rates",
  "Admin Chats",
  "Admin Calls",
  "Admin Reports",
  "Admin App Links",
  "Admin Moderation",
  "Admin Quick Messages",
  "Admin Dashboard",
  "Admin Razorpay",
  "Admin Upload Limits",
]);
