import { Hono } from "hono";
import { cors } from "hono/cors";
import { logger } from "hono/logger";
import { env } from "./config/env";
import { connectMongo } from "./db/mongo";
import { apiRouter } from "./routes";
import { onError, onNotFound } from "./middleware/error";
import type { AppEnv } from "./types/models";

export const app = new Hono<AppEnv>()
  .use(logger())
  .use(
    cors({
      origin: (origin) => {
        if (!origin) return origin;
        // CORS is effectively disabled outside production: any origin is allowed
        // (Flutter web on random ports, LAN devices, admin-ui, etc.).
        if (env.NODE_ENV !== "production") return origin;
        if (env.corsOrigins.includes("*") || env.corsOrigins.includes(origin)) return origin;
        return null;
      },
      allowHeaders: ["Content-Type", "Authorization"],
      allowMethods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
      maxAge: 600,
    }),
  )
  // Lazy connect: a no-op once connected; on serverless the first request of a
  // cold instance opens the (shared, reused) client.
  .use("/api/*", async (_c, next) => {
    await connectMongo();
    await next();
  })
  .route("/api/v1", apiRouter);

app.onError(onError);
app.notFound(onNotFound);

// Vercel entry point: Vercel's Hono detection picks src/app.ts and serves its
// default export (Bun runtime). Local dev uses src/local.ts instead.
export default app;
