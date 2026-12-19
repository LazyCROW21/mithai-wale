import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_notifier.dart';
import 'audit_models.dart';
import 'audit_state.dart';

class AuditViewModel extends Notifier<AuditState> {
  static const int _pageSize = 50;
  Timer? _searchDebounce;
  bool _initialized = false;

  @override
  AuditState build() {
    ref.onDispose(() => _searchDebounce?.cancel());
    if (!_initialized) {
      _initialized = true;
      Future.microtask(loadInitial);
    }
    return const AuditState(isLoading: true);
  }

  Future<void> loadInitial() async {
    await Future.wait([
      _fetchActors(),
      _fetchLogs(reset: true),
    ]);
  }

  Future<void> refresh() => loadInitial();

  Future<void> _fetchActors() async {
    try {
      final api = ref.read(apiClientProvider);
      final raw = await api.get('/audit/actors') as List;
      final actors = [
        for (final item in raw.cast<Map<String, dynamic>>()) AuditActor.fromJson(item),
      ];
      state = state.copyWith(actors: actors);
    } catch (_) {
      // Actors filter list is best-effort; keep existing list on error.
    }
  }

  Map<String, String> _buildQuery({required int offset}) {
    final query = <String, String>{
      'limit': '$_pageSize',
      'offset': '$offset',
    };
    final q = state.searchQuery.trim();
    if (q.isNotEmpty) query['q'] = q;
    if (state.selectedFeature != null) {
      query['feature'] = state.selectedFeature!.apiValue;
    }
    if (state.selectedActorId != null) {
      query['actorId'] = state.selectedActorId!;
    }
    if (state.fromDateTime != null) {
      query['from'] = state.fromDateTime!.toUtc().toIso8601String();
    }
    if (state.toDateTime != null) {
      query['to'] = state.toDateTime!.toUtc().toIso8601String();
    }
    return query;
  }

  Future<void> _fetchLogs({required bool reset}) async {
    if (reset) {
      state = state.copyWith(isLoading: true, error: null);
    } else {
      if (state.isLoadingMore || !state.hasMore) return;
      state = state.copyWith(isLoadingMore: true, error: null);
    }

    try {
      final api = ref.read(apiClientProvider);
      final offset = reset ? 0 : state.items.length;
      final res = await api.get('/audit', query: _buildQuery(offset: offset))
          as Map<String, dynamic>;
      final rawItems = (res['items'] as List).cast<Map<String, dynamic>>();
      final fetched = [for (final item in rawItems) AuditLogEntry.fromJson(item)];
      final total = (res['total'] as num?)?.toInt() ?? fetched.length;

      state = state.copyWith(
        items: reset ? fetched : [...state.items, ...fetched],
        total: total,
        isLoading: false,
        isLoadingMore: false,
        error: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: reset ? e : null,
      );
    }
  }

  void setSearchQuery(String query) {
    if (state.searchQuery == query) return;
    state = state.copyWith(searchQuery: query);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      _fetchLogs(reset: true);
    });
  }

  void setFeature(AuditFeature? feature) {
    if (state.selectedFeature == feature) return;
    state = state.copyWith(selectedFeature: feature);
    _fetchLogs(reset: true);
  }

  void setActorId(String? actorId) {
    if (state.selectedActorId == actorId) return;
    state = state.copyWith(selectedActorId: actorId);
    _fetchLogs(reset: true);
  }

  void setDateRange(DateTime? from, DateTime? to) {
    state = state.copyWith(fromDateTime: from, toDateTime: to);
    _fetchLogs(reset: true);
  }

  void clearFilters() {
    _searchDebounce?.cancel();
    state = state.copyWith(
      searchQuery: '',
      selectedFeature: null,
      selectedActorId: null,
      fromDateTime: null,
      toDateTime: null,
    );
    _fetchLogs(reset: true);
  }

  Future<void> loadMore() => _fetchLogs(reset: false);
}

