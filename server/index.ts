// Re-export of the Hono app. Vercel actually uses src/app.ts (it is checked before
// index.ts); both default-export the same app. Local dev: `bun run dev` (src/local.ts).
export { default } from "./src/app";
