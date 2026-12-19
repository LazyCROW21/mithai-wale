import 'package:flutter/foundation.dart';

import 'audit_models.dart';

@immutable
class AuditState {
  const AuditState({
    this.items = const [],
    this.actors = const [],
    this.total = 0,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
    this.searchQuery = '',
    this.selectedFeature,
    this.selectedActorId,
    this.fromDateTime,
    this.toDateTime,
  });

  final List<AuditLogEntry> items;
  final List<AuditActor> actors;
  final int total;
  final bool isLoading;
  final bool isLoadingMore;
  final Object? error;
  final String searchQuery;
  final AuditFeature? selectedFeature;
  final String? selectedActorId;
  final DateTime? fromDateTime;
  final DateTime? toDateTime;

  bool get hasMore => items.length < total;

  bool get hasActiveFilters =>
      searchQuery.trim().isNotEmpty ||
      selectedFeature != null ||
      selectedActorId != null ||
      fromDateTime != null ||
      toDateTime != null;

  static const _sentinel = Object();

  AuditState copyWith({
    List<AuditLogEntry>? items,
    List<AuditActor>? actors,
    int? total,
    bool? isLoading,
    bool? isLoadingMore,
    Object? error = _sentinel,
    String? searchQuery,
    Object? selectedFeature = _sentinel,
    Object? selectedActorId = _sentinel,
    Object? fromDateTime = _sentinel,
    Object? toDateTime = _sentinel,
  }) {
    return AuditState(
      items: items ?? this.items,
      actors: actors ?? this.actors,
      total: total ?? this.total,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: identical(error, _sentinel) ? this.error : error,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedFeature: identical(selectedFeature, _sentinel)
          ? this.selectedFeature
          : selectedFeature as AuditFeature?,
      selectedActorId: identical(selectedActorId, _sentinel)
          ? this.selectedActorId
          : selectedActorId as String?,
      fromDateTime: identical(fromDateTime, _sentinel)
          ? this.fromDateTime
          : fromDateTime as DateTime?,
      toDateTime: identical(toDateTime, _sentinel)
          ? this.toDateTime
          : toDateTime as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuditState &&
          listEquals(items, other.items) &&
          listEquals(actors, other.actors) &&
          total == other.total &&
          isLoading == other.isLoading &&
          isLoadingMore == other.isLoadingMore &&
          error == other.error &&
          searchQuery == other.searchQuery &&
          selectedFeature == other.selectedFeature &&
          selectedActorId == other.selectedActorId &&
          fromDateTime == other.fromDateTime &&
          toDateTime == other.toDateTime;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(items),
        Object.hashAll(actors),
        total,
        isLoading,
        isLoadingMore,
        error,
        searchQuery,
        selectedFeature,
        selectedActorId,
        fromDateTime,
        toDateTime,
      );
}

