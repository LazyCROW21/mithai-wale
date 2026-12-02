// Checks and deploys the API (server/) to Vercel. Vercel builds it remotely
// (Hono on the Bun runtime), so the local "build" step is a type check.
//   bun scripts/deploy-api.ts [--preview] [--indexes] [--skip-checks]
//
//   --indexes   also ensure MongoDB indexes on the production database. Reads
//               MONGO_URI / MONGO_DB_NAME / JWT_SECRET from server/.env.prod
//               (gitignored) — never from server/.env*, which point at local Mongo.
import { existsSync } from "node:fs";
import { join } from "node:path";
import { SERVER, config, done, fail, flags, readEnvFile, run, step, tool } from "./_lib";

tool("vercel");
const prod = !flags.has("--preview");

if (!existsSync(join(SERVER, ".vercel", "project.json"))) {
  fail("server/ is not linked to a Vercel project. Run `vercel link` inside server/ first.");
}

if (!flags.has("--skip-checks")) {
  step("Type check server");
  await run("bun", ["run", "typecheck"], { cwd: SERVER });
}

if (flags.has("--indexes")) {
  step("Ensure MongoDB indexes (production database)");
  const envPath = join(SERVER, ".env.prod");
  if (!existsSync(envPath)) {
    fail("server/.env.prod not found. Copy server/.env.prod.example to server/.env.prod and fill it in.");
  }
  const prodEnv = await readEnvFile(envPath);
  if (!prodEnv.MONGO_URI || prodEnv.MONGO_URI.startsWith("<")) fail("MONGO_URI missing in server/.env.prod");
  await run("bun", ["run", "db:indexes"], { cwd: SERVER, env: prodEnv });
}

step(`Deploy API → Vercel (${prod ? "production" : "preview"})`);
const out = await run("vercel", ["deploy", ...(prod ? ["--prod"] : [])], { cwd: SERVER, capture: true });
const deploymentUrl = out.trim().split(/\s+/).find((s) => s.startsWith("https://"));

if (prod) {
  // Preview deployments sit behind Vercel's deployment protection, so only check prod.
  step(`Health check ${config.api.url}/api/v1/health`);
  let ok = false;
  for (let i = 0; i < 5 && !ok; i++) {
    try {
      const res = await fetch(`${config.api.url}/api/v1/health`);
      const body = await res.text();
      console.log(`  ${res.status} ${body.slice(0, 200)}`);
      ok = res.ok;
      // Not worth retrying: these won't fix themselves.
      if (body.includes("DEPLOYMENT_NOT_FOUND")) {
        fail(`${config.api.url} is not a domain of this Vercel project. Set api.url in deploy.config.json to the production domain (vercel inspect <deployment> → Aliases).`);
      }
      if (body.includes("FUNCTION_INVOCATION_FAILED")) {
        fail("The API crashed on startup — usually missing env vars. Run `bun run env:push`, redeploy, and check `vercel logs` in server/.");
      }
    } catch (err) {
      console.log(`  ${(err as Error).message}`);
    }
    if (!ok) await Bun.sleep(3000);
  }
  if (!ok) fail("Health check failed. Check `vercel logs` and the project's env vars.");
}

done(`API deployed${deploymentUrl ? `: ${deploymentUrl}` : ""}`);
