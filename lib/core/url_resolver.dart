/// Resolves catalog `cover` / `file` fields that may be absolute or relative.
abstract final class UrlResolver {
  static const String host = 'https://ending-archive.github.io/';
  static const String catalogUrl = '${host}books.json';

  static String resolve(String value) {
    final s = value.trim();
    final lower = s.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) return s;
    final rel = s.startsWith('/') ? s.substring(1) : s;
    return Uri.parse(host).resolve(rel).toString();
  }
}
