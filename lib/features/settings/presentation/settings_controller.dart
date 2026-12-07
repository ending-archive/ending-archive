import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/settings_store.dart';
import '../domain/reader_settings.dart';

class ReaderSettingsController extends Notifier<ReaderSettings> {
  @override
  ReaderSettings build() => SettingsStore.load(ref.watch(sharedPrefsProvider));

  void update(ReaderSettings s) {
    state = s;
    SettingsStore.save(ref.read(sharedPrefsProvider), s);
  }

  void reset() => update(const ReaderSettings());
}

final readerSettingsProvider =
    NotifierProvider<ReaderSettingsController, ReaderSettings>(ReaderSettingsController.new);
