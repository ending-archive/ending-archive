import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../reader/presentation/reader_screen.dart';
import '../data/catalog_repository.dart';
import '../domain/book.dart';
import 'catalog_controller.dart';

Future<void> openBook(BuildContext context, WidgetRef ref, Book b) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  final ready = b.localPath != null && File(b.localPath!).existsSync();
  if (!ready) {
    try {
      await ref.read(downloadsProvider.notifier).start(b);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Download failed. Check your connection.')));
      return;
    }
  }
  await nav.push(
      MaterialPageRoute<void>(builder: (_) => ReaderScreen(bookId: b.id)));
  await ref.read(catalogControllerProvider.notifier).reloadLocal();
}

class BookCard extends ConsumerWidget {
  const BookCard({super.key, required this.book});
  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dl = ref.watch(downloadsProvider)[book.id];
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
          Positioned(top: 8, right: 8, child: _badge(dl)),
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
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              title: Text(book.title),
              subtitle: Text('${book.author} · v${book.version}')),
          if (book.isDownloaded)
            ListTile(
              leading: const Icon(Icons.sync),
              title: Text(
                  book.hasUpdate ? 'Update to latest version' : 'Re-download'),
              onTap: () async {
                Navigator.pop(sheet);
                try {
                  await ref.read(downloadsProvider.notifier).start(book);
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
                await repo.resetProgress(book.id);
                await ctl.reloadLocal();
              },
            ),
        ]),
      ),
    );
  }
}
