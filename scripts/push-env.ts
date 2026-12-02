// Pushes server/.env.prod to the Vercel API project's environment variables.
//   bun scripts/push-env.ts [--dry-run] [--preview]
//
//   --dry-run   validate and list what would be pushed (values masked), push nothing
//   --preview   also set the variables for Preview deployments (default: Production only)
//
// Values are sent over stdin, never as command-line arguments. Existing variables are
// overwritten (--force). Variables removed from the file are NOT deleted on Vercel —
// use `vercel env rm <NAME>` inside server/ for that.
// Changes apply to new deployments only: run `bun run deploy:api` afterwards.
import { existsSync } from "node:fs";
import { join } from "node:path";
import { SERVER, done, fail, flags, readEnvFile, run, step, tool } from "./_lib";

const ENV_FILE = join(SERVER, ".env.prod");

/** Local/Docker-only keys; Vercel provides its own PORT and NODE_ENV. */
const SKIP = new Set(["PORT", "NODE_ENV", "MONGO_USER", "MONGO_PASSWORD"]);
const REQUIRED = ["MONGO_URI", "JWT_SECRET", "SUPERADMIN_USERNAME", "SUPERADMIN_PASSWORD", "CORS_ORIGINS"];
/** Stored as readable "config" vars; everything else is stored as a secret. */
const NOT_SECRET = new Set([
  "MONGO_DB_NAME",
  "CORS_ORIGINS",
  "ACCESS_TOKEN_TTL_SECONDS",
  "REFRESH_TOKEN_TTL_DAYS",
  "ADMIN_TOKEN_TTL_SECONDS",
]);

// ── Load and validate ─────────────────────────────────────────────────────────
if (!existsSync(ENV_FILE)) {
  fail("server/.env.prod not found. Copy server/.env.prod.example to server/.env.prod and fill it in.");
}
const all = await readEnvFile(ENV_FILE);
// VERCEL_* (e.g. VERCEL_OIDC_TOKEN from `vercel env pull`) are platform-provided.
const vars = Object.entries(all).filter(([k, v]) => !SKIP.has(k) && !k.startsWith("VERCEL_") && v !== "");

const problems: string[] = [];
for (const key of REQUIRED) if (!all[key]) problems.push(`${key} is missing or empty`);
for (const [k, v] of vars) if (/change-me|<.*>/i.test(v)) problems.push(`${k} still has a placeholder value`);
if (all.JWT_SECRET && all.JWT_SECRET.length < 32) problems.push("JWT_SECRET must be at least 32 characters");
if (all.SUPERADMIN_PASSWORD && all.SUPERADMIN_PASSWORD.length < 12) problems.push("SUPERADMIN_PASSWORD must be at least 12 characters");
if (all.MONGO_URI && /localhost|127\.0\.0\.1/.test(all.MONGO_URI)) problems.push("MONGO_URI points at localhost");
for (const origin of (all.CORS_ORIGINS ?? "").split(",").map((s) => s.trim()).filter(Boolean)) {
  if (!/^https:\/\/[^/]+$/.test(origin)) problems.push(`CORS_ORIGINS entry "${origin}" must be an https origin with no path`);
}
if (problems.length) fail(`server/.env.prod is not ready:\n  - ${problems.join("\n  - ")}`);

const environments = flags.has("--preview") ? "production,preview" : "production";
const mask = (k: string, v: string) => (NOT_SECRET.has(k) ? v : `${v.slice(0, 2)}${"*".repeat(8)} (${v.length} chars)`);

step(`${vars.length} variables → Vercel (${environments})`);
for (const [k, v] of vars) console.log(`  ${k.padEnd(26)} ${mask(k, v)}${NOT_SECRET.has(k) ? "" : "  [secret]"}`);

if (flags.has("--dry-run")) {
  done("Dry run: nothing pushed.");
  process.exit(0);
}

// ── Push ──────────────────────────────────────────────────────────────────────
tool("vercel");
if (!existsSync(join(SERVER, ".vercel", "project.json"))) {
  fail("server/ is not linked to a Vercel project. Run `vercel link` inside server/ first.");
}
const version = (await run("vercel", ["--version"], { cwd: SERVER, capture: true, quiet: true })).match(/(\d+)\.(\d+)\.\d+/);
if (version && (Number(version[1]) < 64 || (Number(version[1]) === 64 && Number(version[2]) < 6))) {
  fail(`Vercel CLI ${version[0]} is too old (need 64.6+ for --environment). Run \`npm i -g vercel@latest\`.`);
}

for (const [k, v] of vars) {
  console.log(`\n→ ${k}`);
  await run(
    "vercel",
    ["env", "add", k, "--environment", environments, NOT_SECRET.has(k) ? "--no-sensitive" : "--sensitive", "--force", "--yes"],
    { cwd: SERVER, input: v, quiet: true },
  );
}

done(`Pushed ${vars.length} variables. Redeploy for them to take effect: bun run deploy:api`);
