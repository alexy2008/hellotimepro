import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import 'auth.dart';
import 'providers.dart';

class PlazaState {
  const PlazaState({
    this.sort = 'new',
    this.filter = 'all',
    this.q = '',
    this.page = 1,
    this.result,
    this.stats,
    this.featured,
    this.error,
    this.loading = true,
  });
  final String sort, filter, q;
  final int page;
  final PaginatedCapsules? result;
  final PlazaStats? stats;
  final CapsuleListItem? featured;
  final String? error;
  final bool loading;
}

class PlazaNotifier extends Notifier<PlazaState> {
  int _seq = 0;
  Timer? _debounce, _nextOpening;
  String? _summaryQuery;
  bool _active = false;

  @override
  PlazaState build() {
    ref.listen(authProvider.select((v) => v.revision), (_, _) {
      if (_active) fetch(clear: true);
    });
    ref.onDispose(() {
      _seq++;
      _debounce?.cancel();
      _nextOpening?.cancel();
    });
    return const PlazaState();
  }

  void activate() {
    _active = true;
    fetch(clear: true);
  }

  void deactivate() {
    _active = false;
    _seq++;
    _debounce?.cancel();
    _nextOpening?.cancel();
  }

  void _select({String? sort, String? filter, String? q, int? page}) {
    final s = state;
    state = PlazaState(
      sort: sort ?? s.sort,
      filter: filter ?? s.filter,
      q: q ?? s.q,
      page: page ?? 1,
      stats: q == null || q.trim() == _summaryQuery ? s.stats : null,
      featured: s.featured,
    );
    _seq++;
    _debounce?.cancel();
    if (q == null) {
      fetch();
    } else {
      _debounce = Timer(const Duration(milliseconds: 300), fetch);
    }
  }

  void setSort(String v) {
    if (v != state.sort) _select(sort: v);
  }

  void setFilter(String v) {
    if (v != state.filter) _select(filter: v);
  }

  void setQ(String v) {
    if (v != state.q) _select(q: v);
  }

  void setPage(int v) {
    if (v != state.page) _select(page: v);
  }

  Future<void> fetch({bool clear = false}) async {
    if (!_active) return;
    final id = ++_seq;
    final s = state;
    final q = s.q.trim();
    state = PlazaState(
      sort: s.sort,
      filter: s.filter,
      q: s.q,
      page: s.page,
      stats: q == _summaryQuery ? s.stats : null,
      featured: clear ? null : s.featured,
    );
    final client = ref.read(apiClientProvider);
    Future<CapsuleListItem?> spotlight() async {
      try {
        return (await client.plaza(
          sort: 'hot',
          filter: 'unopened',
          pageSize: 1,
        )).items.firstOrNull;
      } catch (_) {
        return null;
      }
    }

    try {
      final (result, stats, featured) = await (
        client.plaza(
          sort: s.sort,
          filter: s.filter,
          q: q,
          page: s.page,
          pageSize: 15,
        ),
        client.plazaStats(q),
        spotlight(),
      ).wait;
      if (id != _seq) return;
      final pages = result.pagination.totalPages;
      if (s.page > 1 && s.page > pages) {
        setPage(pages == 0 ? 1 : pages);
        return;
      }
      _summaryQuery = q;
      state = PlazaState(
        sort: s.sort,
        filter: s.filter,
        q: s.q,
        page: s.page,
        result: result,
        stats: stats,
        featured: featured,
        loading: false,
      );
      _nextOpening?.cancel();
      final next = DateTime.tryParse(stats.nextOpenAt ?? '');
      if (next != null && next.isAfter(DateTime.now())) {
        _nextOpening = Timer(
          next.difference(DateTime.now()) + const Duration(milliseconds: 500),
          fetch,
        );
      }
    } catch (_) {
      if (id != _seq) return;
      state = PlazaState(
        sort: s.sort,
        filter: s.filter,
        q: s.q,
        page: s.page,
        stats: q == _summaryQuery ? s.stats : null,
        featured: s.featured,
        loading: false,
        error: '广场加载失败，请重试。',
      );
    }
  }
}

final plazaProvider = NotifierProvider<PlazaNotifier, PlazaState>(
  PlazaNotifier.new,
);
