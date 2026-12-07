# Ending Archive — Android Flutter e-book reader

Offline-first reader for the catalog at `https://ending-archive.github.io/books.json`.

## Setup
1. `flutter create --platforms=android .` inside this folder (generates `android/`; `lib/` and `pubspec.yaml` are kept).
2. In `android/app/build.gradle` set `minSdkVersion 21` (or higher). `INTERNET` permission is added by the template for debug; add `<uses-permission android:name="android.permission.INTERNET"/>` to `android/app/src/main/AndroidManifest.xml` for release.
3. `flutter pub get`
4. `flutter run` (Flutter >= 3.22, Dart >= 3.3).

## Architecture (feature-first, data → domain → presentation)
```
lib/
  main.dart, app.dart
  core/            url_resolver, database (SQLite schema), app_theme, providers (DI roots)
  features/
    catalog/       domain/book.dart · data/catalog_repository.dart · presentation/ (screen, card, controllers, cache sheet)
    reader/        presentation/ reader_screen + reader_document (paragraph splitting in an isolate)
    settings/      domain/reader_settings · data/settings_store (SharedPreferences) · presentation/ (controller, sheet)
```
State: Riverpod 2 (`AsyncNotifier` for catalog with AsyncValue loading/error, immutable state models, `Notifier`s for filters, downloads, reader settings). Dependencies (DB, prefs, http client) are injected via overridable providers.

## Packages
flutter_riverpod, http, path_provider, path, sqflite, shared_preferences, cached_network_image, flutter_cache_manager, scrollable_positioned_list.

## URL resolution
`UrlResolver.resolve(value)`: values starting with `http://` / `https://` are used verbatim; anything else is resolved against `https://ending-archive.github.io/` (a leading `/` is ignored). Used for both `cover` and `file`.

## Offline & versions
- Catalog: network first (15 s timeout) → validated → written to `books.json` in the documents dir; on failure the cached copy is used and an "Offline" banner is shown.
- Metadata is upserted into SQLite without touching local columns (path, downloaded version, progress).
- Books stream to `books/<id>.txt` via a `.part` file. If the remote `version` differs from `downloaded_version`, the card shows an update badge; long-press → "Update to latest version".
- Covers use the `cached_network_image` disk cache (clearable under About / Cache Management).

## Reading position
Text is split into paragraph blocks (blank-line separated, falling back to lines) and rendered with `ScrollablePositionedList.builder`. Progress = `(block index, char offset inside block, overall %)`. Offsets are stored as a fraction of the block, so after any font/line-height/padding change the reader re-jumps to the same block and same relative position.
