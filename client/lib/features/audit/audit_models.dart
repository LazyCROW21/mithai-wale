import 'package:flutter/foundation.dart';

import '../../l10n/l10n.dart';

enum AuditFeature {
  order('order'),
  paymentLedger('payment_ledger'),
  menuItem('menu_item'),
  inventory('inventory');

  const AuditFeature(this.apiValue);
  final String apiValue;

  static AuditFeature? tryParse(String? value) {
    for (final f in values) {
      if (f.apiValue == value) return f;
    }
    return null;
  }

  String label(AppLocalizations l10n) => switch (this) {
        AuditFeature.order => l10n.auditFeatureOrder,
        AuditFeature.paymentLedger => l10n.auditFeaturePaymentLedger,
        AuditFeature.menuItem => l10n.auditFeatureMenuItem,
        AuditFeature.inventory => l10n.auditFeatureInventory,
      };
}

enum AuditAction {
  create('create'),
  update('update'),
  delete('delete'),
  adjust('adjust');

  const AuditAction(this.apiValue);
  final String apiValue;

  static AuditAction parse(String? value) {
    for (final a in values) {
      if (a.apiValue == value) return a;
    }
    return AuditAction.update;
  }

  String label(AppLocalizations l10n) => switch (this) {
        AuditAction.create => l10n.auditActionCreate,
        AuditAction.update => l10n.auditActionUpdate,
        AuditAction.delete => l10n.auditActionDelete,
        AuditAction.adjust => l10n.auditActionAdjust,
      };
}

@immutable
class AuditActor {
  const AuditActor({
    required this.actorId,
    required this.actorName,
    required this.actorRole,
  });

  final String actorId;
  final String actorName;
  final String actorRole;

  factory AuditActor.fromJson(Map<String, dynamic> json) => AuditActor(
        actorId: json['actorId'] as String? ?? '',
        actorName: json['actorName'] as String? ?? '',
        actorRole: json['actorRole'] as String? ?? '',
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuditActor &&
          actorId == other.actorId &&
          actorName == other.actorName &&
          actorRole == other.actorRole;

  @override
  int get hashCode => Object.hash(actorId, actorName, actorRole);
}

@immutable
class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.feature,
    required this.action,
    required this.entityId,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.summary,
    required this.createdAt,
    this.shopId,
    this.entityLabel,
    this.deviceId,
    this.details,
  });

  final String id;
  final AuditFeature feature;
  final AuditAction action;
  final String entityId;
  final String? shopId;
  final String? entityLabel;
  final String actorId;
  final String actorName;
  final String actorRole;
  final String? deviceId;
  final String summary;
  final Map<String, dynamic>? details;
  final DateTime createdAt;

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    final feature = AuditFeature.tryParse(json['feature'] as String?) ?? AuditFeature.order;
    final rawCreated = json['createdAt'];
    final createdAt = rawCreated is String
        ? DateTime.tryParse(rawCreated)?.toLocal() ?? DateTime.now()
        : DateTime.now();
    return AuditLogEntry(
      id: json['_id'] as String? ?? '',
      feature: feature,
      action: AuditAction.parse(json['action'] as String?),
      entityId: json['entityId'] as String? ?? '',
      shopId: json['shopId'] as String?,
      entityLabel: json['entityLabel'] as String?,
      actorId: json['actorId'] as String? ?? '',
      actorName: json['actorName'] as String? ?? '',
      actorRole: json['actorRole'] as String? ?? '',
      deviceId: json['deviceId'] as String?,
      summary: json['summary'] as String? ?? '',
      details: json['details'] is Map<String, dynamic>
          ? json['details'] as Map<String, dynamic>
          : null,
      createdAt: createdAt,
    );
  }
}

