import { Hono, type MiddlewareHandler } from "hono";
import type { z } from "zod";
import { TenantRepo } from "../db/tenant-repo";
import { auditCollectionChange } from "../lib/audit";
import { notFound } from "../lib/errors";
import { parseBody } from "../lib/validate";
import { requireRole, userOf } from "../middleware/auth";
import type { AppEnv, Role, TenantDoc } from "../types/models";

interface CrudOptions {
  collection: string;
  label: string;
  createSchema: z.ZodType;
  updateSchema: z.ZodType;
  /** Roles allowed to create/update/delete. */
  writeRoles: Role[];
  /** Roles allowed to read. Defaults to every tenant user. */
  readRoles?: Role[];
  /** Extra scope fields derived from the request (e.g. shopId from the path). */
  scope?: (c: { req: { param: (k: string) => string | undefined } }) => Record<string, unknown>;
  /** Mongo sort for list. */
  sort?: Record<string, 1 | -1>;
}

/** Tenant-scoped CRUD router. Assumes `authenticate` (and shop access, if scoped) ran upstream. */
export function crudRouter<T extends TenantDoc>(opts: CrudOptions) {
  const repoOf = (c: Parameters<typeof userOf>[0]) =>
    new TenantRepo<T>(opts.collection, userOf(c).tenantId, opts.scope?.(c) ?? {});
  const write = requireRole(...opts.writeRoles);
  const read: MiddlewareHandler<AppEnv> = opts.readRoles
    ? requireRole(...opts.readRoles)
    : (_c, next) => next();

  return new Hono<AppEnv>()
    .get("/", read, async (c) => c.json(await repoOf(c).list({}, { sort: opts.sort })))
    .get("/:id", read, async (c) => {
      const doc = await repoOf(c).get(c.req.param("id"));
      if (!doc) throw notFound(opts.label);
      return c.json(doc);
    })
    .post("/", write, async (c) => {
      const body = (await parseBody(c, opts.createSchema)) as Parameters<TenantRepo<T>["create"]>[0];
      const doc = await repoOf(c).create(body);
      await auditCollectionChange({
        principal: userOf(c),
        collectionName: opts.collection,
        action: "create",
        entityId: doc._id,
        after: doc as unknown as Record<string, unknown>,
        createdAt: doc.updatedAt,
      });
      return c.json(doc, 201);
    })
    .patch("/:id", write, async (c) => {
      const id = c.req.param("id");
      const repo = repoOf(c);
      const before = await repo.get(id);
      if (!before) throw notFound(opts.label);
      const body = await parseBody(c, opts.updateSchema);
      const doc = await repo.update(id, body as object);
      if (!doc) throw notFound(opts.label);
      await auditCollectionChange({
        principal: userOf(c),
        collectionName: opts.collection,
        action: "update",
        entityId: id,
        before: before as unknown as Record<string, unknown>,
        after: doc as unknown as Record<string, unknown>,
        patchKeys: Object.keys(body as object),
        createdAt: doc.updatedAt,
      });
      return c.json(doc);
    })
    .delete("/:id", write, async (c) => {
      const id = c.req.param("id");
      const repo = repoOf(c);
      const before = await repo.get(id);
      if (!before || !(await repo.remove(id))) throw notFound(opts.label);
      await auditCollectionChange({
        principal: userOf(c),
        collectionName: opts.collection,
        action: "delete",
        entityId: id,
        before: before as unknown as Record<string, unknown>,
      });
      return c.body(null, 204);
    });
}
