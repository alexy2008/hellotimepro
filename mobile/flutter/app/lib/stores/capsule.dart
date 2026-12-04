import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/client.dart';
import '../models/models.dart';
import 'auth.dart';
import 'providers.dart';

const _pageSize = 20;
final capsuleRevisionProvider = NotifierProvider<CapsuleRevision, int>(
  CapsuleRevision.new,
);

class CapsuleRevision extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}

class ListSlice {
  const ListSlice({
    this.items = const [],
    this.total = 0,
    this.loaded = 0,
    this.loading = false,
    this.error,
  });
  final List<CapsuleListItem> items;
  final int total, loaded;
  final bool loading;
  final String? error;
}

final myStatsProvider = FutureProvider.autoDispose<MyStats>((ref) {
  ref.watch(authProvider.select((s) => s.revision));
  ref.watch(capsuleRevisionProvider);
  return ref.read(apiClientProvider).myStats();
});

class CapsuleListState {
  const CapsuleListState({
    this.mine = const ListSlice(),
    this.favorites = const ListSlice(),
  });
  final ListSlice mine, favorites;
}

class CapsuleNotifier extends Notifier<CapsuleListState> {
  int _mineSeq = 0, _favSeq = 0;
  final Set<String> _favoriteBusy = {};

  @override
  CapsuleListState build() {
    ref.listen(authProvider.select((v) => v.revision), (_, _) {
      _mineSeq++;
      _favSeq++;
      _favoriteBusy.clear();
      state = const CapsuleListState();
    });
    return const CapsuleListState();
  }

  void _set(bool favorites, ListSlice slice) => state = favorites
      ? CapsuleListState(mine: state.mine, favorites: slice)
      : CapsuleListState(mine: slice, favorites: state.favorites);

  Future<void> fetchList(bool favorites, {bool more = false}) async {
    final old = favorites ? state.favorites : state.mine;
    final id = favorites ? ++_favSeq : ++_mineSeq;
    final api = ref.read(apiClientProvider);
    final target = (old.loaded == 0 ? 1 : old.loaded) + (more ? 1 : 0);
    _set(
      favorites,
      ListSlice(
        items: old.items,
        total: old.total,
        loaded: old.loaded,
        loading: true,
      ),
    );
    bool current() => id == (favorites ? _favSeq : _mineSeq);
    Future<PaginatedCapsules> fetch(int page) => favorites
        ? api.myFavorites(page: page, pageSize: _pageSize)
        : api.myCapsules(page: page, pageSize: _pageSize);
    try {
      final first = await fetch(1);
      final limit = target.clamp(
        1,
        first.pagination.totalPages.clamp(1, target),
      );
      final items = {for (final item in first.items) item.id: item};
      for (var page = 2; page <= limit; page++) {
        if (!current()) return;
        for (final item in (await fetch(page)).items) {
          items[item.id] = item;
        }
      }
      if (current()) {
        _set(
          favorites,
          ListSlice(
            items: items.values.toList(),
            total: first.pagination.total,
            loaded: limit,
          ),
        );
      }
    } catch (_) {
      if (current()) {
        _set(
          favorites,
          ListSlice(
            items: old.items,
            total: old.total,
            loaded: old.loaded,
            error: '加载失败，请重试。',
          ),
        );
      }
    }
  }

  Future<void> deleteCapsule(String id) async {
    await ref.read(apiClientProvider).deleteMyCapsule(id);
    for (final favorites in [false, true]) {
      final slice = favorites ? state.favorites : state.mine;
      if (slice.items.any((item) => item.id == id)) {
        _set(
          favorites,
          ListSlice(
            items: slice.items.where((item) => item.id != id).toList(),
            total: slice.total - 1,
            loaded: slice.loaded,
          ),
        );
      }
      if (slice.loaded > 0) fetchList(favorites);
    }
    ref.read(capsuleRevisionProvider.notifier).changed();
  }

  Future<int> toggleFavorite(String id, bool active, int count) async {
    final revision = ref.read(authProvider).revision;
    final key = '$revision/$id';
    if (!_favoriteBusy.add(key)) throw StateError('收藏正在更新');
    final api = ref.read(apiClientProvider);
    try {
      int result;
      if (active) {
        await api.unfavorite(id);
        result = count > 0 ? count - 1 : 0;
        final old = state.favorites;
        if (old.items.any((item) => item.id == id)) {
          _set(
            true,
            ListSlice(
              items: old.items.where((item) => item.id != id).toList(),
              total: old.total - 1,
              loaded: old.loaded,
            ),
          );
        }
      } else {
        result = (await api.favorite(id)).favoriteCount;
      }
      if (revision != ref.read(authProvider).revision) {
        throw const SessionChanged();
      }
      if (state.favorites.loaded > 0) fetchList(true);
      ref.read(capsuleRevisionProvider.notifier).changed();
      return result;
    } finally {
      _favoriteBusy.remove(key);
    }
  }
}

final capsuleProvider = NotifierProvider<CapsuleNotifier, CapsuleListState>(
  CapsuleNotifier.new,
);
