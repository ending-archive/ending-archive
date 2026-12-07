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
  (ref) => CatalogRepository(ref.watch(databaseProvider), ref.watch(httpClientProvider)),
);

class CatalogRepository {
  CatalogRepository(this._db, this._client);
  final Database _db;
  final http.Client _client;

  Future<Directory> _docs() => getApplicationDocumentsDirectory();
  Future<File> _catalogCache() async => File(p.join((await _docs()).path, 'books.json'));

  /// Network-first, cache-fallback. Syncs metadata into SQLite, preserving local state.
  Future<CatalogResult> load() async {
    final cache = await _catalogCache();
    String? raw;
    var offline = false;
    try {
      final r = await _client
          .get(Uri.parse(UrlResolver.catalogUrl))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
      raw = utf8.decode(r.bodyBytes);
      _parse(raw); // validate before caching
      await cache.writeAsString(raw);
    } catch (_) {
      offline = true;
      raw = await cache.exists() ? await cache.readAsString() : null;
    }
    if (raw != null) await _sync(_parse(raw));
    final books = await all();
    if (raw == null && books.isEmpty) throw const CatalogUnavailable();
    return CatalogResult(books, offline: offline);
  }

  List<Book> _parse(String raw) {
    final d = jsonDecode(raw);
    final list = d is List ? d : (d is Map ? (d['books'] as List<dynamic>? ?? const []) : const []);
    return [
      for (final e in list)
        if (e is Map<String, dynamic>) Book.fromRemote(e),
    ];
  }

  Future<void> _sync(List<Book> remote) async {
    final batch = _db.batch();
    for (final b in remote) {
      batch.insert('books', b.remoteRow(), conflictAlgorithm: ConflictAlgorithm.ignore);
      batch.update('books', b.remoteRow(), where: 'id = ?', whereArgs: [b.id]);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Book>> all() async => (await _db.query('books')).map(Book.fromRow).toList();

  Future<Book?> byId(int id) async {
    final rows = await _db.query('books', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final b = Book.fromRow(rows.first);
    if (b.localPath != null && !File(b.localPath!).existsSync()) {
      await _db.update('books', {'local_path': null, 'downloaded_version': null},
          where: 'id = ?', whereArgs: [id]);
      return byId(id);
    }
    return b;
  }

  /// Streams the .txt to disk (via a .part file) and records the downloaded version.
  Future<void> download(Book b, void Function(double) onProgress) async {
    final dir = Directory(p.join((await _docs()).path, 'books'));
    await dir.create(recursive: true);
    final target = File(p.join(dir.path, '${b.id}.txt'));
    final tmp = File('${target.path}.part');
    final res = await _client.send(http.Request('GET', Uri.parse(b.fileUrl)));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    final sink = tmp.openWrite();
    var got = 0;
    final total = res.contentLength ?? 0;
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress(got / total);
      }
      await sink.flush();
    } catch (_) {
      await sink.close();
      if (tmp.existsSync()) await tmp.delete();
      rethrow;
    }
    await sink.close();
    await tmp.rename(target.path);
    await _db.update('books', {'local_path': target.path, 'downloaded_version': b.version},
        where: 'id = ?', whereArgs: [b.id]);
  }

  Future<void> saveProgress(int id, int block, int charOffset, double percent) => _db.update(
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

  Future<void> deleteDownload(int id) async {
    final b = await byId(id);
    if (b?.localPath != null) {
      final f = File(b!.localPath!);
      if (f.existsSync()) await f.delete();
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
