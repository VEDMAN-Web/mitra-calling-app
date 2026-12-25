import { NextFunction, Request, Response } from "express";
import multer from "multer";
import { HttpError } from "../utils/HttpError";

export function notFoundHandler(_req: Request, res: Response) {
  res.status(404).json({ message: "Route not found" });
}

export function errorHandler(err: unknown, _req: Request, res: Response, _next: NextFunction) {
  if (err instanceof HttpError) {
    if (err.retryAfterSec) res.setHeader("Retry-After", String(err.retryAfterSec));
    res.status(err.status).json({ message: err.message });
    return;
  }
  if (err instanceof multer.MulterError) {
    const message = err.code === "LIMIT_FILE_SIZE" ? "File is too large" : err.message;
    res.status(400).json({ message });
    return;
  }
  console.error(err);
  res.status(500).json({ message: "Internal server error" });
}
