import 'package:shared_preferences/shared_preferences.dart';

import '../domain/reader_settings.dart';

abstract final class SettingsStore {
  static ReaderSettings load(SharedPreferences p) {
    const d = ReaderSettings();
    T pick<T extends Enum>(List<T> v, String k, T def) {
      final i = p.getInt(k);
      return i != null && i >= 0 && i < v.length ? v[i] : def;
    }

    return ReaderSettings(
      theme: pick(ReaderTheme.values, 'r.theme', d.theme),
      font: pick(ReaderFont.values, 'r.font', d.font),
      align: pick(ReaderAlign.values, 'r.align', d.align),
      fontSize: p.getDouble('r.size') ?? d.fontSize,
      lineHeight: p.getDouble('r.lh') ?? d.lineHeight,
      hPad: p.getDouble('r.h') ?? d.hPad,
      vPad: p.getDouble('r.v') ?? d.vPad,
    );
  }

  static Future<void> save(SharedPreferences p, ReaderSettings s) async {
    await p.setInt('r.theme', s.theme.index);
    await p.setInt('r.font', s.font.index);
    await p.setInt('r.align', s.align.index);
    await p.setDouble('r.size', s.fontSize);
    await p.setDouble('r.lh', s.lineHeight);
    await p.setDouble('r.h', s.hPad);
    await p.setDouble('r.v', s.vPad);
  }
}
