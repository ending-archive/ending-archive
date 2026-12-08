import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/confirm_dialog.dart';
import '../../reader/presentation/reader_screen.dart';
import '../data/catalog_repository.dart';
import '../domain/book.dart';
import 'catalog_controller.dart';

Future<void> openBook(BuildContext context, WidgetRef ref, Book b) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  final repo = ref.read(catalogRepositoryProvider);
  final downloads = ref.read(downloadsProvider.notifier);
  final catalog = ref.read(catalogControllerProvider.notifier);

  var current = await repo.byId(b.id) ?? b;
  if (current.localPath == null) {
    try {
      await downloads.start(b);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Download failed. Check your connection.')));
      return;
    }
    current = await repo.byId(b.id) ?? b;
    if (current.localPath == null) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Book is not available yet. Try again shortly.')));
      return;
    }
  }
  await nav.push(
      MaterialPageRoute<void>(builder: (_) => ReaderScreen(bookId: b.id)));
  await catalog.reloadLocal();
}

class BookCard extends ConsumerWidget {
  const BookCard({super.key, required this.book});
  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dl = ref.watch(downloadsProvider)[book.id];
    final coverPx = (200 * MediaQuery.devicePixelRatioOf(context)).round();
    return GestureDetector(
      onTap: () => dl == null ? openBook(context, ref, book) : null,
      onLongPress: () => _menu(context, ref),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: scheme.outlineVariant),
          color: scheme.surfaceContainerHighest,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          CachedNetworkImage(
            imageUrl: book.coverUrl,
            fit: BoxFit.cover,
            memCacheWidth: coverPx,
            placeholder: (_, __) => const ColoredBox(color: Colors.black12),
            errorWidget: (_, __, ___) => Center(
              child: Icon(Icons.auto_stories,
                  size: 40, color: scheme.onSurface.withValues(alpha: .35)),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [.45, 1],
                colors: [Colors.transparent, Color(0xEE0C0907)],
              ),
            ),
          ),
          Positioned(top: 8, left: 8, child: _badge(dl)),
          Positioned(
            top: 8,
            right: 8,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: IconButton(
                tooltip: 'Book menu',
                icon:
                    const Icon(Icons.more_vert, size: 20, color: Colors.white),
                visualDensity: VisualDensity.compact,
                onPressed: () => _menu(context, ref),
              ),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: book.inProgress ? 12 : 10,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: 'serif',
                          fontSize: 16,
                          height: 1.15,
                          color: Colors.white,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFD9CDB8))),
                ]),
          ),
          if (book.inProgress)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: LinearProgressIndicator(
                  value: book.percent,
                  minHeight: 3,
                  color: scheme.primary,
                  backgroundColor: Colors.white24),
            ),
        ]),
      ),
    );
  }

  Widget _badge(double? dl) {
    Widget child;
    if (dl != null) {
      child = SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
              value: dl == 0 ? null : dl,
              strokeWidth: 2.5,
              color: Colors.white));
    } else if (book.hasUpdate) {
      child = const Icon(Icons.update, size: 18, color: Color(0xFFFFC46B));
    } else if (book.isDownloaded) {
      child = const Icon(Icons.download_done, size: 18, color: Colors.white);
    } else if (book.isUnread) {
      child = const Text('NEW',
          style:
              TextStyle(fontSize: 10, color: Colors.white, letterSpacing: 1));
    } else {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
          color: Colors.black54, borderRadius: BorderRadius.circular(12)),
      child: child,
    );
  }

  void _menu(BuildContext context, WidgetRef ref) {
    final repo = ref.read(catalogRepositoryProvider);
    final ctl = ref.read(catalogControllerProvider.notifier);
    final downloads = ref.read(downloadsProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              title: Text(book.title),
              subtitle: Text('${book.author} · v${book.version}')),
          ListTile(
            leading: Icon(
              book.isFinished
                  ? Icons.radio_button_unchecked
                  : Icons.check_circle_outline,
            ),
            title: Text(
              book.isFinished ? 'Mark as unfinished' : 'Mark as finished',
            ),
            onTap: () async {
              Navigator.pop(sheet);
              if (book.isFinished) {
                await repo.markUnfinished(book.id);
              } else {
                await repo.markFinished(book.id);
              }
              await ctl.reloadLocal();
            },
          ),
          if (book.isDownloaded)
            ListTile(
              leading: const Icon(Icons.sync),
              title: Text(
                  book.hasUpdate ? 'Update to latest version' : 'Re-download'),
              onTap: () async {
                Navigator.pop(sheet);
                try {
                  await downloads.start(book);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Update failed.')));
                  }
                }
              },
            ),
          if (book.isDownloaded)
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Remove download'),
              onTap: () async {
                Navigator.pop(sheet);
                if (!context.mounted) return;
                final ok = await confirmAction(
                  context,
                  title: 'Remove download?',
                  message:
                      '"${book.title}" will be deleted from this device. Your '
                      'reading progress is kept.',
                  confirmLabel: 'Remove',
                );
                if (!ok) return;
                await repo.deleteDownload(book.id);
                await ctl.reloadLocal();
              },
            ),
          if (book.percent > 0)
            ListTile(
              leading: const Icon(Icons.restart_alt),
              title: const Text('Reset progress'),
              onTap: () async {
                Navigator.pop(sheet);
                if (!context.mounted) return;
                final ok = await confirmAction(
                  context,
                  title: 'Reset progress?',
                  message:
                      'Your place in "${book.title}" will be set back to the '
                      'beginning.',
                  confirmLabel: 'Reset',
                );
                if (!ok) return;
                await repo.resetProgress(book.id);
                await ctl.reloadLocal();
              },
            ),
        ]),
      ),
    );
  }
}
