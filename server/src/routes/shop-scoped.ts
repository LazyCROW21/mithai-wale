import { Hono } from "hono";
import { z } from "zod";
import { Collections } from "../db/collections";
import { collection } from "../db/mongo";
import { TenantRepo } from "../db/tenant-repo";
import { auditCollectionChange } from "../lib/audit";
import { notFound } from "../lib/errors";
import { parseBody } from "../lib/validate";
import { requireRole, userOf } from "../middleware/auth";
import type { AppEnv, InventoryItem, InventoryLog, MenuItem, ShopMenuItem } from "../types/models";
import { crudRouter } from "./crud";
import { inventoryDoc } from "../sync/schemas";

const shopScope = (c: { req: { param: (k: string) => string | undefined } }) => ({
  shopId: c.req.param("shopId"),
});

const inventoryCreate = inventoryDoc;

const inventory = crudRouter<InventoryItem>({
  collection: Collections.inventoryItems,
  label: "Inventory item",
  createSchema: inventoryCreate,
  updateSchema: inventoryCreate.partial(),
  writeRoles: ["owner", "manager"],
  readRoles: ["owner", "manager"],
  scope: shopScope,
  sort: { menuItemId: 1 },
}).post("/:id/adjust", requireRole("owner", "manager"), async (c) => {
  const { delta, reason } = await parseBody(
    c,
    z.object({ delta: z.number(), reason: z.string().max(500).optional() }),
  );
  const user = userOf(c);
  const repo = new TenantRepo<InventoryItem>(Collections.inventoryItems, user.tenantId, shopScope(c));
  const id = c.req.param("id");
  // Reject adjustments that would take stock below zero.
  const res = await repo.updateOne(
    { _id: id, ...(delta < 0 ? { quantity: { $gte: -delta } } : {}) },
    { $inc: { quantity: delta }, ...(reason !== undefined ? { $set: { lastAdjustReason: reason } } : {}) },
  );
  if (res.matchedCount === 0) {
    if (!(await repo.get(id))) throw notFound("Inventory item");
    return c.json({ error: { message: "Insufficient stock" } }, 409);
  }
  const updated = await repo.get(id);
  if (updated) {
    const now = new Date();
    await collection<InventoryLog>(Collections.inventoryLogs).insertOne({
      _id: crypto.randomUUID(),
      tenantId: user.tenantId,
      shopId: updated.shopId,
      inventoryItemId: id,
      menuItemId: updated.menuItemId,
      delta,
      previousQuantity: updated.quantity - delta,
      newQuantity: updated.quantity,
      reason: reason ?? "",
      userId: user.id,
      createdAt: now,
    });
    await auditCollectionChange({
      principal: user,
      collectionName: Collections.inventoryItems,
      action: "adjust",
      entityId: id,
      shopId: updated.shopId,
      after: updated as unknown as Record<string, unknown>,
      adjust: {
        delta,
        previousQuantity: updated.quantity - delta,
        newQuantity: updated.quantity,
        reason,
      },
      createdAt: now,
    });
  }
  return c.json(updated);
}).get("/:id/logs", requireRole("owner", "manager"), async (c) => {
  const user = userOf(c);
  const shopId = c.req.param("shopId");
  const id = c.req.param("id");
  const logs = await collection<InventoryLog>(Collections.inventoryLogs)
    .find({ tenantId: user.tenantId, shopId, inventoryItemId: id })
    .sort({ createdAt: -1 })
    .limit(50)
    .toArray();
  return c.json(logs);
});

/** Franchise catalog merged with this shop's overrides. */
const menu = new Hono<AppEnv>()
  .get("/", async (c) => {
    const { tenantId } = userOf(c);
    const items = await new TenantRepo<MenuItem>(Collections.menuItems, tenantId).list({ isAvailable: true });
    const overrides = await new TenantRepo<ShopMenuItem>(Collections.shopMenuItems, tenantId, shopScope(c)).list();
    const byItem = new Map(overrides.map((o) => [o.menuItemId, o]));
    return c.json(
      items.map((item) => {
        const o = byItem.get(item._id);
        return { ...item, enabled: o?.enabled ?? true, price: o?.price ?? item.price };
      }),
    );
  })
  .put(
    "/:menuItemId",
    requireRole("owner", "manager"),
    async (c) => {
      const { tenantId } = userOf(c);
      const menuItemId = c.req.param("menuItemId");
      const body = await parseBody(c, z.object({ enabled: z.boolean(), price: z.number().min(0).optional() }));
      if (!(await new TenantRepo<MenuItem>(Collections.menuItems, tenantId).get(menuItemId))) {
        throw notFound("Menu item");
      }
      const repo = new TenantRepo<ShopMenuItem>(Collections.shopMenuItems, tenantId, shopScope(c));
      const before = await repo.findOne({ menuItemId });
      const set = { enabled: body.enabled, ...(body.price !== undefined ? { price: body.price } : {}) };
      await repo.updateOne(
        { menuItemId },
        {
          $set: set,
          ...(body.price === undefined ? { $unset: { price: "" } } : {}),
          $setOnInsert: { _id: crypto.randomUUID(), createdAt: new Date(), deletedAt: null },
        },
        true,
      );
      const after = await repo.findOne({ menuItemId });
      if (after) {
        await auditCollectionChange({
          principal: userOf(c),
          collectionName: Collections.shopMenuItems,
          action: before ? "update" : "create",
          entityId: after._id,
          shopId: after.shopId,
          before: before as unknown as Record<string, unknown> | null,
          after: after as unknown as Record<string, unknown>,
          patchKeys: ["enabled", "price"],
          createdAt: after.updatedAt,
        });
      }
      return c.json(after);
    },
  );

/** Everything mounted here is already behind authenticate + requireShopAccess. */
export const shopScopedRouter = new Hono<AppEnv>()
  .route("/menu", menu)
  .route("/inventory", inventory);
// Orders and payments are written through /sync/push; read them via
// /orders?shopId= and /payments?shopId=.
