import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/book.dart';
import 'book_card.dart';
import 'cache_sheet.dart';
import 'catalog_controller.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String q) {
    final b = ref.read(browseProvider);
    ref.read(browseProvider.notifier).set(b.copyWith(query: q));
  }

  int? _drawerIndex(StatusFilter f) => switch (f) {
        StatusFilter.all => 0,
        StatusFilter.downloaded => 1,
        StatusFilter.inProgress => 2,
        StatusFilter.finished => 3,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final browse = ref.watch(browseProvider);
    final catalog = ref.watch(catalogControllerProvider);
    final visible = ref.watch(visibleBooksProvider);
    final offline = catalog.valueOrNull?.offline ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: Builder(
          builder: (ctx) => IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                onChanged: _setQuery,
                decoration: const InputDecoration(
                    hintText: 'Search title or author',
                    border: InputBorder.none),
              )
            : const Text('Ending Archive'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() => _searching = !_searching);
              if (!_searching) {
                _search.clear();
                _setQuery('');
              }
            },
          ),
          IconButton(
            tooltip: 'Sort & filter',
            icon: const Icon(Icons.tune),
            onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const _SortFilterSheet()),
          ),
        ],
      ),
      drawer: NavigationDrawer(
        selectedIndex: _drawerIndex(browse.filter),
        onDestinationSelected: (i) {
          Navigator.pop(context);
          if (i == 4) {
            showModalBottomSheet<void>(
                context: context, builder: (_) => const CacheSheet());
            return;
          }
          final f = [
            StatusFilter.all,
            StatusFilter.downloaded,
            StatusFilter.inProgress,
            StatusFilter.finished,
          ][i];
          ref.read(browseProvider.notifier).set(browse.copyWith(filter: f));
        },
        children: const [
          Padding(
            padding: EdgeInsets.fromLTRB(28, 24, 16, 12),
            child: Text('Ending Archive',
                style: TextStyle(fontFamily: 'serif', fontSize: 24)),
          ),
          NavigationDrawerDestination(
              icon: Icon(Icons.menu_book_outlined), label: Text('All Books')),
          NavigationDrawerDestination(
              icon: Icon(Icons.download_done), label: Text('Downloaded')),
          NavigationDrawerDestination(
              icon: Icon(Icons.auto_stories_outlined),
              label: Text('In Progress')),
          NavigationDrawerDestination(
              icon: Icon(Icons.check_circle_outline), label: Text('Finished')),
          NavigationDrawerDestination(
              icon: Icon(Icons.construction_outlined),
              label: Text('Manage Cache')),
        ],
      ),
      body: Column(children: [
        if (offline)
          Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
            child: const Text('Offline — showing cached catalog',
                style: TextStyle(fontSize: 12)),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref
                .refresh(catalogControllerProvider.future)
                .then<void>((_) {}),
            child: visible.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => _Message(
                  icon: Icons.cloud_off, text: '$e\nPull down to retry.'),
              data: (books) => books.isEmpty
                  ? const _Message(
                      icon: Icons.menu_book_outlined, text: 'No books found.')
                  : _Grid(books: books),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.books});
  final List<Book> books;
  @override
  Widget build(BuildContext context) => GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 200,
          childAspectRatio: .66,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: books.length,
        itemBuilder: (_, i) => BookCard(book: books[i]),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.sizeOf(context).height * .6,
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon,
                  size: 48, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(text, textAlign: TextAlign.center),
              ),
            ]),
          ),
        ],
      );
}

class _SortFilterSheet extends ConsumerWidget {
  const _SortFilterSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(browseProvider);
    final c = ref.read(browseProvider.notifier);
    const sortLabels = {
      SortOrder.newest: 'Newest',
      SortOrder.oldest: 'Oldest',
      SortOrder.titleAz: 'Title A–Z',
      SortOrder.titleZa: 'Title Z–A',
      SortOrder.author: 'Author',
    };
    const filterLabels = {
      StatusFilter.all: 'All',
      StatusFilter.downloaded: 'Downloaded',
      StatusFilter.unread: 'Unread',
      StatusFilter.inProgress: 'In progress',
      StatusFilter.lastRead: 'Last read',
      StatusFilter.finished: 'Finished',
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: double.infinity,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SORT BY', style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final e in sortLabels.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: s.sort == e.key,
                      onSelected: (_) => c.set(s.copyWith(sort: e.key)),
                    ),
                ]),
                const SizedBox(height: 16),
                Text('SHOW', style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final e in filterLabels.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: s.filter == e.key,
                      onSelected: (_) => c.set(s.copyWith(filter: e.key)),
                    ),
                ]),
              ]),
        ),
      ),
    );
  }
}
