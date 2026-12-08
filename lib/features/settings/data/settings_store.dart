import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/reader_settings.dart';

abstract final class SettingsStore {
  static const _key = 'reader.settings.v2';

  /// Never throws. Order: new JSON key -> legacy per-key (index based) -> defaults.
  static ReaderSettings load(SharedPreferences p) {
    try {
      final raw = p.getString(_key);
      if (raw != null) {
        final j = jsonDecode(raw);
        if (j is Map<String, dynamic>) return ReaderSettings.fromJson(j);
      }
    } catch (_) {
      // Corrupt value or wrong type: fall through to legacy / defaults.
    }
    try {
      return _loadLegacy(p);
    } catch (_) {
      return const ReaderSettings();
    }
  }

  /// One write instead of seven. Errors are swallowed so callers can fire and forget.
  static Future<void> save(SharedPreferences p, ReaderSettings s) async {
    try {
      await p.setString(_key, jsonEncode(s.toJson()));
    } catch (_) {
      // Persisting preferences is best effort.
    }
  }

  // --- legacy format (r.theme, r.font, ... stored as enum indexes) ---------
  // Only read so existing users keep their settings; never written again.

  static ReaderSettings _loadLegacy(SharedPreferences p) {
    const d = ReaderSettings();
    T pick<T extends Enum>(List<T> v, String k, T def) {
      final i = p.get(k);
      return i is int && i >= 0 && i < v.length ? v[i] : def;
    }

    double num0(String k, double def) {
      final v = p.get(k);
      return v is num && v.isFinite ? v.toDouble() : def;
    }

    return ReaderSettings(
      theme: pick(ReaderTheme.values, 'r.theme', d.theme),
      font: pick(ReaderFont.values, 'r.font', d.font),
      align: pick(ReaderAlign.values, 'r.align', d.align),
      fontSize: num0('r.size', d.fontSize),
      lineHeight: num0('r.lh', d.lineHeight),
      hPad: num0('r.h', d.hPad),
      vPad: num0('r.v', d.vPad),
    ).clamped();
  }
}
