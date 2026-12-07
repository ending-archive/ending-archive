import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

abstract final class AppDatabase {
  static Future<Database> open() async => openDatabase(
        p.join(await getDatabasesPath(), 'ending_archive.db'),
        version: 1,
        onCreate: (db, _) => db.execute('''
CREATE TABLE books(
  id INTEGER PRIMARY KEY,
  version TEXT NOT NULL, author TEXT NOT NULL, added TEXT NOT NULL,
  title TEXT NOT NULL, cover TEXT NOT NULL, file TEXT NOT NULL,
  local_path TEXT, downloaded_version TEXT,
  block_index INTEGER NOT NULL DEFAULT 0,
  char_offset INTEGER NOT NULL DEFAULT 0,
  percent REAL NOT NULL DEFAULT 0,
  last_read INTEGER)'''),
      );
}
