abstract final class UrlResolver {
  static const String host = 'https://ending-archive.github.io/';
  static const String catalogUrl = '${host}books.json';

  static String resolve(String value) {
    final s = value.trim();
    if (s.isEmpty) return '';
    final lower = s.toLowerCase();

    if (s.startsWith('//')) return 'https:$s';
    if (lower.startsWith('https://')) return s;
    if (lower.startsWith('http://')) return 'https://${s.substring(7)}';

    final rel = s.replaceFirst(RegExp(r'^/+'), '');
    final encoded = rel.split('/').map(_encodeSegment).join('/');
    return Uri.parse(host).resolve(encoded).toString();
  }

  static String _encodeSegment(String seg) {
    String raw;
    try {
      raw = Uri.decodeComponent(seg);
    } catch (_) {
      raw = seg;
    }
    return Uri.encodeComponent(raw);
  }
}
