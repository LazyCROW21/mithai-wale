# Deployment

| Part | Host | Source | Script |
|---|---|---|---|
| API | Vercel (Hono on Bun runtime, region `bom1`) | `server/` | `bun run deploy:api` |
| Flutter web app | Cloudflare Pages `mithai-wale-app` | `client/` | `bun run deploy:app` |
| Admin UI | Cloudflare Pages `mithai-wale-admin` | `admin-ui/` | `bun run deploy:admin` |

Public URLs and project names live in [deploy.config.json](deploy.config.json). Secrets never go there.

## One-time setup

1. **CLIs**: `npm i -g vercel wrangler`, then `vercel login` and `wrangler login`.
2. **MongoDB Atlas**: create a cluster (ideally `ap-south-1` / Mumbai), a database user scoped to the app database, and allow `0.0.0.0/0` in Network Access (Vercel has no fixed IPs).
3. **Vercel API project**: in `server/` run `vercel link` (create a new project; Framework Preset Hono, no build command). Put the API's production URL in `deploy.config.json` → `api.url`.
4. **Cloudflare Pages projects** (once each):
   ```
   wrangler pages project create mithai-wale-app --production-branch=main
   wrangler pages project create mithai-wale-admin --production-branch=main
   ```
   Put their URLs in `deploy.config.json`.
5. **Production env vars**: fill in `server/.env.prod` (copy of [server/.env.prod.example](server/.env.prod.example)), then push it to Vercel — see [Environment variables](#environment-variables).
6. **Indexes**: `bun run deploy:api -- --indexes` once (and again whenever `server/src/db/indexes.ts` changes). It reads the production `MONGO_URI` from `server/.env.prod`.

## Environment variables

Env vars are **not** uploaded with the code: `.vercelignore` excludes every `.env*` file, so Vercel only sees what is set in the project settings. `server/.env.prod` is the local source of truth for them; it is gitignored and never uploaded.

| Var | Value |
|---|---|
| `MONGO_URI` | Atlas connection string |
| `MONGO_DB_NAME` | `mithai_wale` |
| `JWT_SECRET` | 48+ random chars |
| `ACCESS_TOKEN_TTL_SECONDS` / `REFRESH_TOKEN_TTL_DAYS` | `900` / `30` |
| `CORS_ORIGINS` | the Cloudflare Pages origins, comma-separated, e.g. `https://mithai-wale-app.pages.dev,https://mithai-wale-admin.pages.dev` |
| `SUPERADMIN_USERNAME` | admin login name |
| `SUPERADMIN_PASSWORD` | 12+ chars, long passphrase |
| `ADMIN_TOKEN_TTL_SECONDS` | `300` |

```
bun run env:push -- --dry-run   # validate the file, list vars with secrets masked
bun run env:push                # push to Vercel Production (overwrites existing values)
bun run env:push -- --preview   # …to Production and Preview
bun run deploy:api              # env changes only apply to new deployments
```

The push script rejects placeholders, a localhost `MONGO_URI`, a short `JWT_SECRET`/`SUPERADMIN_PASSWORD` and non-https `CORS_ORIGINS`. It skips local-only keys (`PORT`, `NODE_ENV`, `MONGO_USER`, `MONGO_PASSWORD`), stores credentials as Vercel *sensitive* vars (write-only in the dashboard), and sends values over stdin so they don't appear in shell history or process lists. Removing a line from the file does not delete the var on Vercel; use `vercel env rm <NAME>` in `server/`. Needs Vercel CLI 64.6+.

The Cloudflare sites need no env vars: the API URL is baked into the build from `deploy.config.json`.

## Everyday use

```
bun run env:push                   # server/.env.prod → Vercel env vars
bun run deploy:api                 # type check → vercel deploy --prod → health check
bun run deploy:api -- --indexes    # …also ensure Mongo indexes first
bun run deploy:app                 # flutter build web → wrangler pages deploy
bun run deploy:admin               # vite build → wrangler pages deploy
bun run build:app                  # build only (client/build/web)
bun run build:admin                # build only (admin-ui/dist)
```

Flags: `--preview` (preview deploy instead of production), `--skip-build` (deploy the existing build), `--skip-checks` (API: skip type check), `--allow-http` (build against a non-https API for local testing). `API_URL=https://… bun run build:app` overrides the API URL for one build.

Deploy the API first when a change spans server and clients.

## Admin access

The admin UI is protected by the static super admin credentials (`SUPERADMIN_USERNAME` / `SUPERADMIN_PASSWORD`). A login grants a 5-minute access token with no refresh token; the UI shows a countdown and returns to the sign-in screen on expiry. Failed logins are limited to 5 per IP per 15 minutes. To rotate the password, change it in `server/.env.prod`, then `bun run env:push` and `bun run deploy:api`.
