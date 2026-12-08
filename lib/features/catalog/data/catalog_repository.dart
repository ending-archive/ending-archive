import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/providers.dart';
import '../../../core/url_resolver.dart';
import '../domain/book.dart';

class CatalogUnavailable implements Exception {
  const CatalogUnavailable();
  @override
  String toString() => 'No network connection and no cached catalog yet.';
}

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(
      ref.watch(databaseProvider), ref.watch(httpClientProvider)),
);

class CatalogRepository {
  CatalogRepository(this._db, this._client);
  final Database _db;
  final http.Client _client;

  static const _catalogTimeout = Duration(seconds: 15);
  static const _connectTimeout = Duration(seconds: 20);
  static const _chunkTimeout = Duration(seconds: 30);

  Future<Directory> _docs() => getApplicationDocumentsDirectory();
  Future<File> _catalogCache() async =>
      File(p.join((await _docs()).path, 'books.json'));

  // --- catalog

  Future<CatalogResult?> loadLocal() async {
    final books = await all();
    if (books.isEmpty) return null;
    return CatalogResult(books, offline: false);
  }

  Future<CatalogResult> load() async {
    final cache = await _catalogCache();

    List<Book>? remote;
    String? rawRemote;
    try {
      final r = await _client
          .get(Uri.parse(UrlResolver.catalogUrl))
          .timeout(_catalogTimeout);
      if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
      rawRemote = utf8.decode(r.bodyBytes);
      remote = _parse(rawRemote);
    } catch (_) {
      remote = null;
    }

    var offline = false;
    if (remote != null && rawRemote != null) {
      await _writeCacheAtomically(cache, rawRemote);
    } else {
      offline = true;
      remote = await _readCacheSafely(cache);
    }

    if (remote != null) await _sync(remote, prune: !offline);
    final books = await all();
    if (remote == null && books.isEmpty) throw const CatalogUnavailable();
    return CatalogResult(books, offline: offline);
  }

  Future<void> _writeCacheAtomically(File cache, String raw) async {
    try {
      final tmp = File('${cache.path}.tmp');
      await tmp.writeAsString(raw, flush: true);
      await tmp.rename(cache.path);
    } catch (_) {
      // Disk full / I/O error: keep going with the in-memory copy.
    }
  }

  Future<List<Book>?> _readCacheSafely(File cache) async {
    try {
      if (!await cache.exists()) return null;
      return _parse(await cache.readAsString());
    } catch (_) {
      try {
        if (cache.existsSync()) await cache.delete();
      } catch (_) {}
      return null;
    }
  }

  List<Book> _parse(String raw) {
    final d = jsonDecode(raw);
    final Object? list = d is List ? d : (d is Map ? d['books'] : null);
    if (list is! List) {
      throw const FormatException('Catalog has no book list.');
    }
    final out = <Book>[];
    final seen = <int>{};
    for (final e in list) {
      if (e is! Map<String, dynamic>) continue;
      try {
        final b = Book.fromRemote(e);
        if (b.file.trim().isEmpty) continue;
        if (!seen.add(b.id)) continue;
        out.add(b);
      } catch (_) {
        // Bad entry (missing / non-numeric id, wrong types): skip it only.
      }
    }
    return out;
  }

  Future<void> _sync(List<Book> remote, {bool prune = false}) async {
    final batch = _db.batch();
    for (final b in remote) {
      batch.insert('books', b.remoteRow(),
          conflictAlgorithm: ConflictAlgorithm.ignore);
      batch.update('books', b.remoteRow(), where: 'id = ?', whereArgs: [b.id]);
    }
    await batch.commit(noResult: true);
    if (prune) await _pruneRemoved(remote);
  }

  Future<void> _pruneRemoved(List<Book> remote) async {
    if (remote.isEmpty) return;
    final keep = {for (final b in remote) b.id};
    final rows = await _db
        .query('books', columns: ['id', 'local_path', 'percent', 'last_read']);
    final batch = _db.batch();
    var any = false;
    for (final r in rows) {
      final id = r['id']! as int;
      if (keep.contains(id)) continue;
      final hasStake = r['local_path'] != null ||
          ((r['percent'] as num?) ?? 0) > 0 ||
          r['last_read'] != null;
      if (hasStake) continue;
      batch.delete('books', where: 'id = ?', whereArgs: [id]);
      any = true;
    }
    if (any) await batch.commit(noResult: true);
  }

  // --- books

  Future<List<Book>> all() async =>
      (await _db.query('books')).map(Book.fromRow).toList();

  Future<Book?> byId(int id) async {
    final rows = await _db.query('books', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final b = Book.fromRow(rows.first);
    if (b.localPath != null && !File(b.localPath!).existsSync()) {
      await _db.update(
          'books', {'local_path': null, 'downloaded_version': null},
          where: 'id = ?', whereArgs: [id]);
      final fixed = await _db.query('books', where: 'id = ?', whereArgs: [id]);
      return fixed.isEmpty ? null : Book.fromRow(fixed.first);
    }
    return b;
  }

  Future<void> download(Book b, void Function(double) onProgress) async {
    if (b.file.trim().isEmpty) throw const HttpException('Book has no file.');
    final dir = Directory(p.join((await _docs()).path, 'books'));
    await dir.create(recursive: true);
    final target = File(p.join(dir.path, '${b.id}.txt'));
    final tmp = File('${target.path}.part');
    if (tmp.existsSync()) await tmp.delete();

    final res = await _client
        .send(http.Request('GET', Uri.parse(b.fileUrl)))
        .timeout(_connectTimeout);
    if (res.statusCode != 200) {
      try {
        await res.stream.drain<void>();
      } catch (_) {}
      throw HttpException('HTTP ${res.statusCode}');
    }

    final sink = tmp.openWrite();
    var got = 0;
    final total = res.contentLength ?? 0;
    try {
      await for (final chunk in res.stream.timeout(_chunkTimeout)) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress((got / total).clamp(0.0, 1.0));
      }
      await sink.flush();
      await sink.close();
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      if (tmp.existsSync()) await tmp.delete();
      rethrow;
    }
    if (got == 0) {
      if (tmp.existsSync()) await tmp.delete();
      throw const HttpException('Downloaded file is empty.');
    }
    await tmp.rename(target.path);
    await _db.update(
        'books', {'local_path': target.path, 'downloaded_version': b.version},
        where: 'id = ?', whereArgs: [b.id]);
  }

  Future<void> saveProgress(
          int id, int block, int charOffset, double percent) =>
      _db.update(
        'books',
        {
          'block_index': block,
          'char_offset': charOffset,
          'percent': percent,
          'last_read': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> resetProgress(int id) => _db.update(
        'books',
        {'block_index': 0, 'char_offset': 0, 'percent': 0, 'last_read': null},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> markFinished(int id) => _db.update(
        'books',
        {'percent': 1.0, 'last_read': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> markUnfinished(int id) => _db.update(
        'books',
        {'percent': 0.97},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> deleteDownload(int id) async {
    final b = await byId(id);
    if (b?.localPath != null) {
      final f = File(b!.localPath!);
      if (f.existsSync()) await f.delete();
      final part = File('${b.localPath!}.part');
      if (part.existsSync()) await part.delete();
    }
    await _db.update('books', {'local_path': null, 'downloaded_version': null},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAllDownloads() async {
    for (final b in await all()) {
      if (b.isDownloaded) await deleteDownload(b.id);
    }
  }

  Future<void> clearCatalogCache() async {
    final f = await _catalogCache();
    if (f.existsSync()) await f.delete();
  }

  Future<({int count, int bytes})> downloadStats() async {
    var n = 0, bytes = 0;
    for (final b in await all()) {
      if (b.localPath != null && File(b.localPath!).existsSync()) {
        n++;
        bytes += File(b.localPath!).lengthSync();
      }
    }
    return (count: n, bytes: bytes);
  }
}
