import { Request, Response } from "express";
import { getAppLinks } from "../services/appLinks.service";
import { AppLinkApp } from "../../config/appLinks";

// Public: both apps need their links on screens that can be opened before login.
// Each app only gets its own three links.
export function publicAppLinksFor(app: AppLinkApp) {
  return async (_req: Request, res: Response) => {
    const { links } = await getAppLinks();
    res.json({ links: links[app] });
  };
}
