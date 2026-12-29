import "dotenv/config";

import http from "http";
import express, { Request } from "express";
import swaggerUi from "swagger-ui-express";
import { connectDB } from "./config/db";
import apiRoutes from "./routes";
import userSwaggerSpec from "./user/swagger/user.swagger";
import partnerSwaggerSpec from "./partner/swagger/partner.swagger";
import adminSwaggerSpec from "./admin/swagger/admin.swagger";
import { errorHandler, notFoundHandler } from "./common/middleware/errorHandler";
import { initChatSocket } from "./sockets/chat.socket";
import { connectedIds } from "./sockets/connections";
import { UPLOADS_ROOT } from "./config/upload";
import { sweepOnStartup } from "./shared/services/presence.service";
import { markStaleRingingCallsMissed } from "./sockets/calls.socket";
import { endAllOngoingCallsOnStartup } from "./shared/services/call.service";
import { startHeartbeat } from "./shared/services/heartbeat.service";
import { startPlayReporting } from "./shared/services/playReporting.service";
import { startMissedPaymentCheck } from "./shared/services/missedPayments.service";
import { logPushStatus } from "./common/utils/onesignal";
import { logModerationStatus } from "./common/moderation/moderation.service";
import { loadModerationOverrides } from "./shared/services/moderationSettings.service";
import { seedAdminFromEnv } from "./shared/services/adminSeed.service";
import { stopAllFakePartnerCalls } from "./shared/services/fakePartnerCall.service";
import { seedDefaultCallEmojis } from "./shared/services/callEmoji.service";
import { seedDefaultQuickMessages } from "./shared/services/quickMessage.service";

const app = express();
const httpServer = http.createServer(app);
const io = initChatSocket(httpServer);
app.set("io", io);
app.use(
  express.json({
    verify: (req: Request, _res, buf) => {
      req.rawBody = buf;
    },
  })
);

app.get("/health", (_req, res) => {
  res.json({ status: "ok" });
});

// How many people have each app open at this moment. For the SparkBeta admin panel on this same server only:
// requests from outside arrive through nginx (which adds X-Real-IP) or from another address.
app.get("/live", (req, res, next) => {
  const from = req.socket.remoteAddress ?? "";
  if (req.headers["x-real-ip"] || !["127.0.0.1", "::1", "::ffff:127.0.0.1"].includes(from)) return next();
  res.json({ users: connectedIds("user").length, partners: connectedIds("partner").length });
});

app.use("/uploads", express.static(UPLOADS_ROOT));
app.use("/user/api-docs", swaggerUi.serveFiles(userSwaggerSpec), swaggerUi.setup(userSwaggerSpec));
app.use("/partner/api-docs", swaggerUi.serveFiles(partnerSwaggerSpec), swaggerUi.setup(partnerSwaggerSpec));
app.use("/admin/api-docs", swaggerUi.serveFiles(adminSwaggerSpec), swaggerUi.setup(adminSwaggerSpec));
app.use("/api", apiRoutes);

app.use(notFoundHandler);
app.use(errorHandler);

const PORT = process.env.PORT || 5000;
const MONGODB_URI = process.env.MONGODB_URI || "mongodb://localhost:27017/mitra_calling_app";

logPushStatus();

connectDB(MONGODB_URI)
  .then(() => loadModerationOverrides())
  .then(() => logModerationStatus())
  .then(() => seedAdminFromEnv())
  .then(() => seedDefaultCallEmojis())
  .then(() => seedDefaultQuickMessages())
  .then(() => sweepOnStartup())
  .then(() => markStaleRingingCallsMissed())
  .then(() => endAllOngoingCallsOnStartup(io))
  .then(() => stopAllFakePartnerCalls())
  .then(() => startHeartbeat())
  .then(() => startPlayReporting())
  .then(() => startMissedPaymentCheck())
  .then(() => {
    httpServer.listen(PORT, () => {
      console.log(`Server running on port ${PORT}`);
    });
  })
  .catch((err) => {
    console.error("Failed to connect to MongoDB", err);
    process.exit(1);
  });
