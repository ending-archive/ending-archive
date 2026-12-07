import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Text split into lazily-rendered paragraph blocks with cumulative char counts.
@immutable
class ReaderDocument {
  const ReaderDocument(this.blocks, this.cumulative, this.total);
  final List<String> blocks;
  final List<int> cumulative; // chars before block i
  final int total;

  double percentAt(int block, int charOffset) => total == 0
      ? 0
      : ((cumulative[block] + charOffset) / total).clamp(0.0, 1.0);

  static Future<ReaderDocument> fromBytes(Uint8List bytes) =>
      compute(_parse, bytes);
}

ReaderDocument _parse(Uint8List bytes) {
  final text = utf8
      .decode(bytes, allowMalformed: true)
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  var parts = text
      .split(RegExp(r'\n[ \t]*\n+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (parts.length < 20) {
    // Hard-wrapped / single-newline texts: fall back to line blocks.
    parts = text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  final cum = <int>[];
  var n = 0;
  for (final b in parts) {
    cum.add(n);
    n += b.length;
  }
  return ReaderDocument(parts, cum, n);
}
