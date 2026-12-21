// Links shown in the Terms & Conditions / Privacy Policy / Help & Support screens of the two apps.
// Admin can override each one; until then (or if a value is missing) these defaults are served.
export const APP_LINK_FIELDS = ["termsUrl", "privacyUrl", "helpUrl"] as const;
export const APP_LINK_APPS = ["user", "partner"] as const;

export type AppLinkField = (typeof APP_LINK_FIELDS)[number];
export type AppLinkApp = (typeof APP_LINK_APPS)[number];
export type AppLinkSet = Record<AppLinkField, string>;
export type AppLinks = Record<AppLinkApp, AppLinkSet>;

export const DEFAULT_APP_LINKS: AppLinks = {
  user: {
    termsUrl: "https://crushcalls.blogspot.com/p/terms-conditions.html",
    privacyUrl: "https://crushcalls.blogspot.com/p/privacy-policy.html",
    helpUrl: "https://crushcalls.blogspot.com/p/help-support.html",
  },
  partner: {
    termsUrl: "https://crushcallspartnerapp.blogspot.com/p/terms-conditions.html",
    privacyUrl: "https://crushcallspartnerapp.blogspot.com/p/privacy-policy.html",
    helpUrl: "https://crushcallspartnerapp.blogspot.com/p/help-support.html",
  },
};
