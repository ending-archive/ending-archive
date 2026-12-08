import 'dart:convert';

import 'package:flutter/foundation.dart';

@immutable
class ReaderDocument {
  const ReaderDocument(this.blocks, this.cumulative, this.total);
  final List<String> blocks;
  final List<int> cumulative;
  final int total;

  double percentAt(int block, int charOffset) {
    if (total == 0 || blocks.isEmpty) return 0;
    final b = block.clamp(0, blocks.length - 1);
    final offset = charOffset.clamp(0, blocks[b].length);
    return ((cumulative[b] + offset) / total).clamp(0.0, 1.0);
  }

  static Future<ReaderDocument> fromBytes(Uint8List bytes) =>
      compute(_parse, bytes);
}

const int _maxBlockChars = 2000;

final RegExp _blankLine = RegExp(r'\n[ \t]*\n+');
final RegExp _sentenceBreak = RegExp(r'''(?<=[.!?…]["”’)\]]*)\s+''');
final RegExp _lineBreakWs = RegExp(r'[ \t]*\n[ \t]*');

ReaderDocument _parse(Uint8List bytes) {
  final text = _decode(bytes).replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  var parts = text
      .split(_blankLine)
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  if (parts.length < 20) {
    parts = text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  } else if (_looksHardWrapped(parts)) {
    parts = [for (final p in parts) _unwrap(p)];
  }

  final blocks = <String>[
    for (final p in parts) ..._splitLong(p),
  ];

  final cum = <int>[];
  var n = 0;
  for (final b in blocks) {
    cum.add(n);
    n += b.length;
  }
  return ReaderDocument(blocks, cum, n);
}

String _decode(Uint8List bytes) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = latin1.decode(bytes);
  }
  if (text.isNotEmpty && text.codeUnitAt(0) == 0xFEFF) {
    text = text.substring(1);
  }
  return text;
}

double _meanBodyLine(List<String> lines) {
  if (lines.length < 2) return 0;
  var sum = 0;
  for (var i = 0; i < lines.length - 1; i++) {
    sum += lines[i].trim().length;
  }
  return sum / (lines.length - 1);
}

bool _looksHardWrapped(List<String> parts) {
  var multi = 0, wrapped = 0;
  for (final p in parts) {
    final lines = p.split('\n');
    if (lines.length < 3) continue;
    multi++;
    if (_isWrappedParagraph(lines)) wrapped++;
  }
  return multi >= 3 && wrapped / multi >= 0.6;
}

bool _isWrappedParagraph(List<String> lines) {
  final avg = _meanBodyLine(lines);
  if (avg < 40 || avg > 110) return false;
  var maxLen = 0;
  for (var i = 0; i < lines.length - 1; i++) {
    final l = lines[i].trim().length;
    if (l > maxLen) maxLen = l;
  }
  if (maxLen == 0) return false;
  var closeToMax = 0;
  for (var i = 0; i < lines.length - 1; i++) {
    if (lines[i].trim().length >= maxLen * 0.8) closeToMax++;
  }
  return closeToMax / (lines.length - 1) >= 0.6;
}

String _unwrap(String paragraph) {
  if (!paragraph.contains('\n')) return paragraph;
  final lines = paragraph.split('\n');
  if (lines.length >= 2 && _meanBodyLine(lines) < 40) return paragraph;
  return paragraph.replaceAll(_lineBreakWs, ' ');
}

List<String> _splitLong(String s) {
  if (s.length <= _maxBlockChars) return [s];
  final out = <String>[];
  final buf = StringBuffer();

  void flush() {
    final t = buf.toString().trim();
    if (t.isNotEmpty) out.add(t);
    buf.clear();
  }

  for (final sentence in s.split(_sentenceBreak)) {
    if (sentence.isEmpty) continue;
    if (sentence.length > _maxBlockChars) {
      flush();
      out.addAll(_hardSplit(sentence));
      continue;
    }
    if (buf.length + sentence.length + 1 > _maxBlockChars) flush();
    if (buf.isNotEmpty) buf.write(' ');
    buf.write(sentence);
  }
  flush();
  return out;
}

List<String> _hardSplit(String s) {
  final out = <String>[];
  var start = 0;
  while (start < s.length) {
    var end = start + _maxBlockChars;
    if (end >= s.length) {
      out.add(s.substring(start).trim());
      break;
    }
    final space = s.lastIndexOf(' ', end);
    if (space > start) end = space;
    out.add(s.substring(start, end).trim());
    start = end;
  }
  return out.where((e) => e.isNotEmpty).toList();
}
