export const securitySchemes = {
  bearerAuth: {
    type: "http",
    scheme: "bearer",
    bearerFormat: "JWT",
  },
};

export const schemas = {
  ModerationSettings: {
    type: "object",
    properties: {
      enabled: { type: "boolean", example: true },
      threshold: { type: "number", example: 0.8, description: "Images: rejected when the risk (chance of medium + high) is at or above this" },
      videoThreshold: { type: "number", example: 0.8, description: "Videos: rejected when at least 2 checked frames (or one frame 97%+) are at or above this" },
      scanAdmin: { type: "boolean", example: false, description: "Also check uploads made from the admin panel" },
    },
  },
  AppLinkSet: {
    type: "object",
    properties: {
      termsUrl: { type: "string", format: "uri", example: "https://example.com/terms.html" },
      privacyUrl: { type: "string", format: "uri", example: "https://example.com/privacy.html" },
      helpUrl: { type: "string", format: "uri", example: "https://example.com/help.html" },
    },
  },
  AppLinks: {
    type: "object",
    properties: {
      user: { $ref: "#/components/schemas/AppLinkSet" },
      partner: { $ref: "#/components/schemas/AppLinkSet" },
    },
  },
  User: {
    type: "object",
    properties: {
      _id: { type: "string" },
      isGuest: { type: "boolean" },
      phone: { type: "string" },
      name: { type: "string" },
      age: { type: "number" },
      bio: { type: "string" },
      avatarUrl: { type: "string" },
      imageUrl: { type: "string" },
      diamondBalance: { type: "number" },
      freeCallAvailable: { type: "boolean" },
    },
  },
  Message: {
    type: "object",
    properties: {
      _id: { type: "string" },
      conversationId: { type: "string" },
      senderRole: { type: "string", enum: ["user", "partner"] },
      type: { type: "string", enum: ["text", "image", "call"] },
      text: { type: "string" },
      imageUrl: { type: "string" },
      createdAt: { type: "string", format: "date-time" },
    },
  },
  Partner: {
    type: "object",
    properties: {
      _id: { type: "string" },
      phone: { type: "string" },
      email: { type: "string" },
      name: { type: "string" },
      age: { type: "number" },
      languages: { type: "array", items: { type: "string" } },
      bio: { type: "string" },
      avatarUrl: { type: "string" },
      isOnline: { type: "boolean" },
      isReal: { type: "boolean", description: "True once an admin approves a partner who signed up herself via the partner app. Admin-added partners stay false." },
      verificationStatus: { type: "string", enum: ["not_submitted", "in_review", "approved", "rejected"] },
    },
  },
  Gift: {
    type: "object",
    properties: {
      id: { type: "string" },
      label: { type: "string" },
      emoji: { type: "string" },
      diamonds: { type: "number" },
    },
  },
  DiamondPackage: {
    type: "object",
    properties: {
      _id: { type: "string" },
      id: { type: "string" },
      diamonds: { type: "number" },
      label: { type: "string" },
      priceInr: { type: "number" },
      bestValue: { type: "boolean" },
      createdAt: { type: "string", format: "date-time" },
    },
  },
  CallLog: {
    type: "object",
    properties: {
      _id: { type: "string" },
      callerId: { type: "string" },
      partnerId: { type: "string" },
      type: { type: "string", enum: ["video"] },
      status: { type: "string", enum: ["pending", "ongoing", "declined", "completed"] },
      initiatedBy: { type: "string", enum: ["user", "partner"] },
      requestedAt: { type: "string", format: "date-time" },
      acceptedAt: { type: "string", format: "date-time" },
      endedAt: { type: "string", format: "date-time" },
      durationSeconds: { type: "number" },
      diamondsCharged: { type: "number" },
    },
  },
  Error: {
    type: "object",
    properties: {
      message: { type: "string" },
    },
  },
};
