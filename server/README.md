# server

To install dependencies:

```bash
bun install
```

To run:

```bash
bun run dev
```

`src/app.ts` default-exports the Hono app and is the Vercel entry (Vercel's Hono detection picks it); `src/local.ts` runs the local server.
Env files: `.env.example` documents local settings; `.env.prod` (from `.env.prod.example`, gitignored) holds the production values pushed to Vercel with `bun run env:push` from the repo root.
Deployment: see [../DEPLOY.md](../DEPLOY.md).

This project was created using `bun init` in bun v1.3.14. [Bun](https://bun.com) is a fast all-in-one JavaScript runtime.
