import { Hono } from "hono";
import type { Filter } from "mongodb";
import { z } from "zod";
import { Collections } from "../db/collections";
import { collection } from "../db/mongo";
import { userOf } from "../middleware/auth";
import type { AppEnv, AuditFeature, AuditLog } from "../types/models";

const querySchema = z.object({
  feature: z.enum(["order", "payment_ledger", "menu_item", "inventory"]).optional(),
  actorId: z.string().min(1).max(100).optional(),
  shopId: z.string().min(1).max(100).optional(),
  q: z.string().max(120).optional(),
  from: z.coerce.date().optional(),
  to: z.coerce.date().optional(),
  limit: z.coerce.number().int().min(1).max(100).default(50),
  offset: z.coerce.number().int().min(0).default(0),
});

function escapeRegex(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

export const auditRouter = new Hono<AppEnv>()
  .get("/", async (c) => {
    const parsed = querySchema.safeParse(c.req.query());
    if (!parsed.success) {
      return c.json({ error: { code: "INVALID_QUERY", message: z.prettifyError(parsed.error) } }, 400);
    }

    const { feature, actorId, shopId, q, from, to, limit, offset } = parsed.data;
    const { tenantId } = userOf(c);

    const filter: Filter<AuditLog> = { tenantId };
    if (feature) filter.feature = feature as AuditFeature;
    if (actorId) filter.actorId = actorId;
    if (shopId) filter.shopId = shopId;

    if (from || to) {
      const range: { $gte?: Date; $lte?: Date } = {};
      if (from) range.$gte = from;
      if (to) range.$lte = to;
      filter.createdAt = range;
    }

    const trimmed = q?.trim();
    if (trimmed) {
      const regex = { $regex: escapeRegex(trimmed), $options: "i" };
      filter.$or = [
        { actorName: regex },
        { entityLabel: regex },
        { summary: regex },
        { entityId: regex },
      ];
    }

    const col = collection<AuditLog>(Collections.auditLogs);
    const [items, total] = await Promise.all([
      col.find(filter).sort({ createdAt: -1, _id: -1 }).skip(offset).limit(limit).toArray(),
      col.countDocuments(filter),
    ]);

    return c.json({ items, total, limit, offset });
  })
  .get("/actors", async (c) => {
    const { tenantId } = userOf(c);
    const actors = await collection<AuditLog>(Collections.auditLogs)
      .aggregate<{ actorId: string; actorName: string; actorRole: string }>([
        { $match: { tenantId } },
        { $sort: { createdAt: -1 } },
        {
          $group: {
            _id: "$actorId",
            actorName: { $first: "$actorName" },
            actorRole: { $first: "$actorRole" },
          },
        },
        { $project: { _id: 0, actorId: "$_id", actorName: 1, actorRole: 1 } },
        { $sort: { actorName: 1 } },
      ])
      .toArray();
    return c.json(actors);
  });

