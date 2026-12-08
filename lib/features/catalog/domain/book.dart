import 'package:flutter/foundation.dart';

import '../../../core/url_resolver.dart';

@immutable
class Book {
  const Book({
    required this.id,
    required this.version,
    required this.author,
    required this.added,
    required this.title,
    required this.cover,
    required this.file,
    this.localPath,
    this.downloadedVersion,
    this.blockIndex = 0,
    this.charOffset = 0,
    this.percent = 0,
    this.lastReadAt,
  });

  final int id;
  final String version, author, added, title, cover, file;
  final String? localPath, downloadedVersion;
  final int blockIndex, charOffset;
  final double percent;
  final DateTime? lastReadAt;

  factory Book.fromRemote(Map<String, dynamic> j) => Book(
        id: (j['id'] as num).toInt(),
        version: '${j['version'] ?? '1'}',
        author: '${j['author'] ?? 'Unknown'}',
        added: '${j['added'] ?? ''}',
        title: '${j['title'] ?? 'Untitled'}',
        cover: '${j['cover'] ?? ''}',
        file: '${j['file'] ?? ''}',
      );

  factory Book.fromRow(Map<String, Object?> r) => Book(
        id: r['id']! as int,
        version: r['version']! as String,
        author: r['author']! as String,
        added: r['added']! as String,
        title: r['title']! as String,
        cover: r['cover']! as String,
        file: r['file']! as String,
        localPath: r['local_path'] as String?,
        downloadedVersion: r['downloaded_version'] as String?,
        blockIndex: r['block_index']! as int,
        charOffset: r['char_offset']! as int,
        percent: (r['percent']! as num).toDouble(),
        lastReadAt: r['last_read'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(r['last_read']! as int),
      );

  Map<String, Object?> remoteRow() => {
        'id': id,
        'version': version,
        'author': author,
        'added': added,
        'title': title,
        'cover': cover,
        'file': file,
      };

  String get coverUrl => UrlResolver.resolve(cover);
  String get fileUrl => UrlResolver.resolve(file);
  bool get isDownloaded => localPath != null;
  bool get hasUpdate => isDownloaded && downloadedVersion != version;
  bool get isFinished => percent >= 0.98;
  bool get inProgress => percent > 0 && percent < 0.98;
  bool get isUnread => lastReadAt == null && percent == 0;
}

@immutable
class CatalogResult {
  const CatalogResult(this.books, {required this.offline});
  final List<Book> books;
  final bool offline;
}
