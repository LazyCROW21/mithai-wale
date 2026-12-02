// Local / Docker entry point. (Vercel uses ../index.ts instead.)
import { networkInterfaces } from "node:os";
import { app } from "./app";
import { env } from "./config/env";
import { connectMongo, disconnectMongo } from "./db/mongo";
import { ensureIndexes } from "./db/indexes";

// Host part of the Mongo URI, without credentials (safe to log).
const mongoHost = env.MONGO_URI.replace(/^mongodb(\+srv)?:\/\//, "")
  .replace(/^[^@/]*@/, "")
  .split(/[/?]/)[0];

console.log(`Environment: ${env.NODE_ENV}`);
await connectMongo();
await ensureIndexes();
console.log(`MongoDB connected: ${mongoHost} (db: ${env.MONGO_DB_NAME})`);

// Port: `bun dev --port 4000` (or `-p 4000`) overrides PORT from .env.
const portArgIndex = Bun.argv.findIndex((a) => a === "--port" || a === "-p");
const portArg = portArgIndex >= 0 ? Bun.argv[portArgIndex + 1] : Bun.argv.find((a) => a.startsWith("--port="))?.slice(7);
const port = portArg ? Number(portArg) : env.PORT;
if (!Number.isInteger(port) || port <= 0 || port > 65535) throw new Error(`Invalid port: ${portArg}`);

// Bind on all interfaces so phones / other devices on the LAN can reach the API.
const server = Bun.serve({ hostname: "0.0.0.0", port, fetch: app.fetch });
console.log(`Server listening on http://localhost:${server.port}`);
for (const addrs of Object.values(networkInterfaces())) {
  for (const a of addrs ?? []) {
    if (a.family === "IPv4" && !a.internal) console.log(`  LAN: http://${a.address}:${server.port}`);
  }
}

const shutdown = async () => {
  await server.stop();
  await disconnectMongo();
  process.exit(0);
};
process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);
