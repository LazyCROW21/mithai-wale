import { Collections } from "../db/collections";
import { collection } from "../db/mongo";
import type { AuditAction, AuditFeature, AuditLog, MenuItem, Principal } from "../types/models";

type UserPrincipal = Extract<Principal, { kind: "user" }>;

const COLLECTION_FEATURE_MAP: Readonly<Record<string, AuditFeature>> = {
  [Collections.orders]: "order",
  [Collections.payments]: "payment_ledger",
  [Collections.menuItems]: "menu_item",
  [Collections.shopMenuItems]: "menu_item",
  [Collections.inventoryItems]: "inventory",
};

const IGNORED_DIFF_KEYS = new Set([
  "_id",
  "tenantId",
  "createdAt",
  "updatedAt",
  "deletedAt",
  "updatedBy",
]);

export function collectionToAuditFeature(collectionName: string): AuditFeature | null {
  return COLLECTION_FEATURE_MAP[collectionName] ?? null;
}

export interface RecordAuditInput {
  principal: UserPrincipal;
  feature: AuditFeature;
  action: AuditAction;
  entityId: string;
  shopId?: string | null;
  entityLabel?: string | null;
  deviceId?: string | null;
  summary: string;
  details?: Record<string, unknown> | null;
  createdAt?: Date;
}

export async function recordAudit(input: RecordAuditInput): Promise<void> {
  try {
    const doc: AuditLog = {
      _id: crypto.randomUUID(),
      tenantId: input.principal.tenantId,
      shopId: input.shopId ?? null,
      feature: input.feature,
      action: input.action,
      entityId: input.entityId,
      entityLabel: input.entityLabel ?? null,
      actorId: input.principal.id,
      actorName: input.principal.name,
      actorRole: input.principal.role,
      deviceId: input.deviceId ?? null,
      summary: input.summary,
      details: input.details ?? null,
      createdAt: input.createdAt ?? new Date(),
    };
    await collection<AuditLog>(Collections.auditLogs).insertOne(doc);
  } catch (err) {
    console.error("Failed to record audit log", err);
  }
}

function valuesEqual(a: unknown, b: unknown): boolean {
  if (a === b) return true;
  if (a instanceof Date && b instanceof Date) return a.getTime() === b.getTime();
  return JSON.stringify(a) === JSON.stringify(b);
}

function computeChanges(
  before: Record<string, unknown>,
  after: Record<string, unknown>,
  keys?: string[],
): Record<string, { from: unknown; to: unknown }> {
  const candidates = keys ?? Object.keys(after);
  const changes: Record<string, { from: unknown; to: unknown }> = {};
  for (const key of candidates) {
    if (IGNORED_DIFF_KEYS.has(key)) continue;
    if (!valuesEqual(before[key], after[key])) {
      changes[key] = { from: before[key] ?? null, to: after[key] ?? null };
    }
  }
  return changes;
}

function formatValue(v: unknown): string {
  if (v === null || v === undefined) return "—";
  if (Array.isArray(v)) return `${v.length} items`;
  if (v instanceof Date) return v.toISOString();
  return String(v);
}

async function resolveMenuItemTitle(tenantId: string, menuItemId: unknown): Promise<string | null> {
  if (typeof menuItemId !== "string" || !menuItemId) return null;
  const item = await collection<MenuItem>(Collections.menuItems).findOne(
    { _id: menuItemId, tenantId },
    { projection: { title: 1 } },
  );
  return item?.title ?? null;
}

export interface AuditCollectionChangeInput {
  principal: UserPrincipal;
  collectionName: string;
  action: AuditAction;
  entityId: string;
  shopId?: string | null;
  deviceId?: string | null;
  before?: Record<string, unknown> | null;
  after?: Record<string, unknown> | null;
  patchKeys?: string[];
  adjust?: { delta: number; previousQuantity: number; newQuantity: number; reason?: string };
  createdAt?: Date;
}

export async function auditCollectionChange(input: AuditCollectionChangeInput): Promise<void> {
  const feature = collectionToAuditFeature(input.collectionName);
  if (!feature) return;

  const doc = input.after ?? input.before ?? {};
  const shopId = input.shopId ?? (typeof doc.shopId === "string" ? doc.shopId : null);

  let entityLabel: string | null = null;
  let summary = "";
  let details: Record<string, unknown> | null = null;

  if (feature === "order") {
    const token = typeof doc.token === "string" && doc.token ? doc.token : null;
    const customer = typeof doc.customerName === "string" && doc.customerName ? doc.customerName : null;
    entityLabel = [token, customer].filter(Boolean).join(" · ") || `Order ${input.entityId.slice(0, 8)}`;

    if (input.action === "create") {
      summary = `Created order (₹${doc.totalBill ?? 0}, ${doc.status ?? "Placed"})`;
      details = {
        totalBill: doc.totalBill,
        status: doc.status,
        customerName: doc.customerName,
        customerPhone: doc.customerPhone,
        token: doc.token ?? null,
        itemCount: Array.isArray(doc.items) ? doc.items.length : 0,
      };
    } else if (input.action === "update" && input.before && input.after) {
      const changes = computeChanges(input.before, input.after, input.patchKeys);
      const keys = Object.keys(changes);
      summary =
        keys.length === 0
          ? "Updated order"
          : `Updated order: ${keys
              .slice(0, 3)
              .map((k) => `${k} (${formatValue(changes[k].from)} → ${formatValue(changes[k].to)})`)
              .join(", ")}${keys.length > 3 ? ` +${keys.length - 3} more` : ""}`;
      details = { changes };
    } else if (input.action === "delete") {
      summary = `Deleted order (₹${doc.totalBill ?? 0})`;
      details = { totalBill: doc.totalBill, status: doc.status, customerName: doc.customerName };
    }
  } else if (feature === "payment_ledger") {
    const customer = typeof doc.customerName === "string" && doc.customerName ? doc.customerName : null;
    const mode = typeof doc.paymentMode === "string" ? doc.paymentMode : "";
    entityLabel = customer || mode || `Payment ${input.entityId.slice(0, 8)}`;
    const typeLabel = doc.type === "debit" ? "debit" : "credit";

    if (input.action === "create") {
      summary = `Recorded ${typeLabel} ₹${doc.amount ?? 0} (${mode})`;
    } else if (input.action === "delete") {
      summary = `Deleted ${typeLabel} ₹${doc.amount ?? 0} (${mode})`;
    } else {
      summary = `Updated ${typeLabel} ₹${doc.amount ?? 0}`;
    }
    details = {
      orderId: doc.orderId,
      amount: doc.amount,
      type: doc.type,
      paymentMode: doc.paymentMode,
      customerName: doc.customerName,
      note: doc.note,
      referenceNumber: doc.referenceNumber ?? null,
    };
  } else if (feature === "menu_item") {
    const isOverride = input.collectionName === Collections.shopMenuItems;
    const title =
      typeof doc.title === "string" && doc.title
        ? doc.title
        : await resolveMenuItemTitle(input.principal.tenantId, doc.menuItemId);
    entityLabel = title ?? (isOverride ? `Menu item ${String(doc.menuItemId ?? "").slice(0, 8)}` : `Menu item ${input.entityId.slice(0, 8)}`);

    if (input.action === "create") {
      summary = isOverride
        ? `Set shop menu override (enabled: ${doc.enabled ?? true})`
        : `Created menu item (₹${doc.price ?? 0}/${doc.unit ?? ""})`;
      details = isOverride
        ? { menuItemId: doc.menuItemId, enabled: doc.enabled, price: doc.price ?? null }
        : { title: doc.title, price: doc.price, unit: doc.unit, isAvailable: doc.isAvailable, categoryId: doc.categoryId ?? null };
    } else if (input.action === "update" && input.before && input.after) {
      const changes = computeChanges(input.before, input.after, input.patchKeys);
      const keys = Object.keys(changes);
      summary =
        keys.length === 0
          ? isOverride
            ? "Updated shop menu override"
            : "Updated menu item"
          : `Updated ${isOverride ? "shop menu override" : "menu item"}: ${keys
              .slice(0, 3)
              .map((k) => `${k} (${formatValue(changes[k].from)} → ${formatValue(changes[k].to)})`)
              .join(", ")}${keys.length > 3 ? ` +${keys.length - 3} more` : ""}`;
      details = { changes };
    } else if (input.action === "delete") {
      summary = `Deleted menu item (${doc.title ?? entityLabel})`;
      details = { title: doc.title, price: doc.price, unit: doc.unit };
    }
  } else if (feature === "inventory") {
    const title = await resolveMenuItemTitle(input.principal.tenantId, doc.menuItemId);
    entityLabel = title ?? `Inventory ${input.entityId.slice(0, 8)}`;

    if (input.action === "adjust" && input.adjust) {
      const sign = input.adjust.delta >= 0 ? "+" : "";
      const reasonPart = input.adjust.reason ? ` (${input.adjust.reason})` : "";
      summary = `Adjusted stock ${sign}${input.adjust.delta} ${doc.unit ?? ""}${reasonPart}`.trim();
      details = {
        menuItemId: doc.menuItemId,
        delta: input.adjust.delta,
        previousQuantity: input.adjust.previousQuantity,
        newQuantity: input.adjust.newQuantity,
        unit: doc.unit,
        reason: input.adjust.reason ?? "",
      };
    } else if (input.action === "create") {
      summary = `Created inventory (${doc.quantity ?? 0} ${doc.unit ?? ""})`.trim();
      details = {
        menuItemId: doc.menuItemId,
        quantity: doc.quantity,
        unit: doc.unit,
        lowStockThreshold: doc.lowStockThreshold,
      };
    } else if (input.action === "update" && input.before && input.after) {
      const changes = computeChanges(input.before, input.after, input.patchKeys);
      const keys = Object.keys(changes);
      summary =
        keys.length === 0
          ? "Updated inventory"
          : `Updated inventory: ${keys
              .slice(0, 3)
              .map((k) => `${k} (${formatValue(changes[k].from)} → ${formatValue(changes[k].to)})`)
              .join(", ")}${keys.length > 3 ? ` +${keys.length - 3} more` : ""}`;
      details = { changes };
    } else if (input.action === "delete") {
      summary = `Deleted inventory (${doc.quantity ?? 0} ${doc.unit ?? ""})`.trim();
      details = { menuItemId: doc.menuItemId, quantity: doc.quantity, unit: doc.unit };
    }
  }

  await recordAudit({
    principal: input.principal,
    feature,
    action: input.action,
    entityId: input.entityId,
    shopId,
    entityLabel,
    deviceId: input.deviceId,
    summary: summary || `${input.action} ${feature}`,
    details,
    createdAt: input.createdAt,
  });
}

