import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/confirm_dialog.dart';
import '../data/catalog_repository.dart';
import 'catalog_controller.dart';

class CacheSheet extends ConsumerStatefulWidget {
  const CacheSheet({super.key});
  @override
  ConsumerState<CacheSheet> createState() => _CacheSheetState();
}

class _CacheSheetState extends ConsumerState<CacheSheet> {
  late Future<({int count, int bytes})> _stats =
      ref.read(catalogRepositoryProvider).downloadStats();

  void _refresh() => setState(
      () => _stats = ref.read(catalogRepositoryProvider).downloadStats());

  Future<void> _runCacheAction({
    required Future<void> Function() action,
    required String successMessage,
    required String failureMessage,
    bool closeOnSuccess = false,
    Future<void> Function()? afterAction,
    String? afterActionFailureMessage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (_) {
      if (messenger.mounted) _showSnackBar(messenger, failureMessage);
      return;
    }

    var message = successMessage;
    try {
      await afterAction?.call();
    } catch (error, stackTrace) {
      debugPrint('Cache action follow-up failed: $error\n$stackTrace');
      message = afterActionFailureMessage ?? successMessage;
    }

    if (closeOnSuccess && mounted) Navigator.pop(context);
    if (messenger.mounted) _showSnackBar(messenger, message);
  }

  void _showSnackBar(ScaffoldMessengerState messenger, String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDeleteAll(CatalogRepository repo) async {
    final ok = await confirmAction(
      context,
      title: 'Delete downloads?',
      message: 'Every downloaded book will be removed from this device. '
          'Your reading progress is kept, and you can download them again later.',
      confirmLabel: 'Delete all',
    );
    if (!ok || !mounted) return;
    await _runCacheAction(
      action: repo.deleteAllDownloads,
      afterAction: () async {
        await ref.read(catalogControllerProvider.notifier).reloadLocal();
        _refresh();
      },
      successMessage: 'All downloaded books deleted.',
      failureMessage: 'Could not delete downloaded books.',
      closeOnSuccess: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(catalogRepositoryProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Manage Cache',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontFamily: 'serif')),
              const SizedBox(height: 12),
              FutureBuilder<({int count, int bytes})>(
                future: _stats,
                builder: (_, snap) => Text(
                  snap.hasError
                      ? 'Could not read storage usage.'
                      : snap.hasData
                          ? '${snap.data!.count} books downloaded · ${(snap.data!.bytes / 1048576).toStringAsFixed(2)} MB'
                          : 'Calculating…',
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.file_download_off_outlined),
                title: const Text('Delete all downloaded books'),
                onTap: () => _confirmDeleteAll(repo),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.image_not_supported_outlined),
                title: const Text('Clear cover image cache'),
                onTap: () => _runCacheAction(
                  action: () => DefaultCacheManager().emptyCache(),
                  successMessage: 'Cover image cache cleared.',
                  failureMessage: 'Could not clear cover image cache.',
                  closeOnSuccess: true,
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.cloud_off_outlined),
                title: const Text('Clear cached catalog'),
                onTap: () => _runCacheAction(
                  action: repo.clearCatalogCache,
                  successMessage: 'Cached catalog cleared.',
                  failureMessage: 'Could not clear cached catalog.',
                  closeOnSuccess: true,
                ),
              ),
            ]),
      ),
    );
  }
}
