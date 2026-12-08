import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/catalog_repository.dart';
import '../domain/book.dart';

T _enumFromIndex<T extends Enum>(List<T> values, int? index, T fallback) =>
    index != null && index >= 0 && index < values.length
        ? values[index]
        : fallback;

class CatalogController extends AsyncNotifier<CatalogResult> {
  Future<void>? _inFlight;

  @override
  Future<CatalogResult> build() async {
    final repo = ref.read(catalogRepositoryProvider);
    final local = await repo.loadLocal();
    if (local != null) {
      // Show local data right away; sync in the background. Scheduled on the
      // event queue so it can never publish state before build() completes.
      unawaited(Future<void>(refresh));
      return local;
    }
    return repo.load();
  }

  /// Syncs with the network and resolves only when that is finished, so
  /// pull-to-refresh shows its spinner for the real duration.
  /// Concurrent calls share a single in-flight request.
  Future<void> refresh() =>
      _inFlight ??= _refresh().whenComplete(() => _inFlight = null);

  Future<void> _refresh() async {
    final repo = ref.read(catalogRepositoryProvider);
    try {
      final r = await repo.load();
      // Re-read the DB at assignment time. r.books may be seconds old and a
      // download could have completed meanwhile.
      state = AsyncData(CatalogResult(await repo.all(), offline: r.offline));
    } catch (e, st) {
      // Never replace books that are already on screen with an error.
      if (state.valueOrNull == null) state = AsyncError(e, st);
    }
  }

  Future<void> reloadLocal() async {
    final cur = state.valueOrNull;
    if (cur == null) return;
    state = AsyncData(CatalogResult(
        await ref.read(catalogRepositoryProvider).all(),
        offline: cur.offline));
  }
}

final catalogControllerProvider =
    AsyncNotifierProvider<CatalogController, CatalogResult>(
        CatalogController.new);

class DownloadsController extends Notifier<Map<int, double>> {
  @override
  Map<int, double> build() => const {};

  Future<void> start(Book b) async {
    if (state.containsKey(b.id)) return;
    state = {...state, b.id: 0};
    try {
      await ref.read(catalogRepositoryProvider).download(
            b,
            (v) => state = {...state, b.id: v},
          );
    } finally {
      state = Map.of(state)..remove(b.id);
      await ref.read(catalogControllerProvider.notifier).reloadLocal();
    }
  }
}

final downloadsProvider =
    NotifierProvider<DownloadsController, Map<int, double>>(
        DownloadsController.new);

enum SortOrder { newest, oldest, titleAz, titleZa, author }

enum StatusFilter { all, downloaded, unread, inProgress, lastRead, finished }

@immutable
class BrowseState {
  const BrowseState(
      {this.query = '',
      this.sort = SortOrder.newest,
      this.filter = StatusFilter.all});
  final String query;
  final SortOrder sort;
  final StatusFilter filter;

  BrowseState copyWith(
          {String? query, SortOrder? sort, StatusFilter? filter}) =>
      BrowseState(
          query: query ?? this.query,
          sort: sort ?? this.sort,
          filter: filter ?? this.filter);
}

class BrowseController extends Notifier<BrowseState> {
  @override
  BrowseState build() {
    final prefs = ref.watch(sharedPrefsProvider);
    return BrowseState(
      sort: _enumFromIndex(
          SortOrder.values, prefs.getInt('catalog.sort'), SortOrder.newest),
      filter: _enumFromIndex(StatusFilter.values,
          prefs.getInt('catalog.filter'), StatusFilter.all),
    );
  }

  void set(BrowseState s) {
    final previous = state;
    state = s;
    final prefs = ref.read(sharedPrefsProvider);
    if (s.sort != previous.sort) {
      prefs.setInt('catalog.sort', s.sort.index);
    }
    if (s.filter != previous.filter) {
      prefs.setInt('catalog.filter', s.filter.index);
    }
  }
}

final browseProvider =
    NotifierProvider<BrowseController, BrowseState>(BrowseController.new);

final visibleBooksProvider = Provider<AsyncValue<List<Book>>>((ref) {
  final s = ref.watch(browseProvider);
  return ref.watch(catalogControllerProvider).whenData((r) {
    final q = s.query.trim().toLowerCase();
    final list = r.books.where((b) {
      final match = q.isEmpty ||
          b.title.toLowerCase().contains(q) ||
          b.author.toLowerCase().contains(q);
      final ok = switch (s.filter) {
        StatusFilter.all => true,
        StatusFilter.downloaded => b.isDownloaded,
        StatusFilter.unread => b.isUnread,
        StatusFilter.inProgress => b.inProgress,
        StatusFilter.lastRead => b.lastReadAt != null,
        StatusFilter.finished => b.isFinished,
      };
      return match && ok;
    }).toList();
    int cmp(Book a, Book b) => switch (s.sort) {
          SortOrder.newest => b.added.compareTo(a.added),
          SortOrder.oldest => a.added.compareTo(b.added),
          SortOrder.titleAz =>
            a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          SortOrder.titleZa =>
            b.title.toLowerCase().compareTo(a.title.toLowerCase()),
          SortOrder.author =>
            a.author.toLowerCase().compareTo(b.author.toLowerCase()),
        };
    if (s.filter == StatusFilter.lastRead) {
      list.sort((a, b) => b.lastReadAt!.compareTo(a.lastReadAt!));
    } else {
      list.sort(cmp);
    }
    return list;
  });
});
