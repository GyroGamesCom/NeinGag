/// A piece of comment text, optionally linked to [url].
class LinkSegment {
  const LinkSegment(this.text, {this.url});

  final String text;

  /// Absolute URL when this segment is a hyperlink, null for plain text.
  final String? url;

  bool get isLink => url != null;
}

/// Common top-level domains, used to recognise links that were pasted without
/// a scheme or a `www.` prefix (for example `9gag.com/gag/abc`).
const _tlds = [
  'com',
  'org',
  'net',
  'edu',
  'gov',
  'mil',
  'int',
  'info',
  'biz',
  'name',
  'app',
  'dev',
  'xyz',
  'online',
  'site',
  'website',
  'blog',
  'news',
  'store',
  'shop',
  'tech',
  'art',
  'design',
  'photo',
  'video',
  'media',
  'social',
  'io',
  'ai',
  'co',
  'me',
  'tv',
  'ly',
  'be',
  'gg',
  'fm',
  'to',
  'cc',
  'ws',
  'gl',
  'sh',
  'ac',
  'am',
  'uk',
  'de',
  'fr',
  'es',
  'it',
  'nl',
  'ru',
  'jp',
  'kr',
  'in',
  'au',
  'ca',
  'us',
  'ch',
  'se',
  'no',
  'fi',
  'dk',
  'pl',
  'br',
  'mx',
  'nz',
  'za',
  'ie',
  'at',
  'cz',
  'gr',
  'pt',
  'tr',
  'il',
  'ae',
  'sg',
  'hk',
  'tw',
  'th',
  'id',
  'my',
  'ph',
  'vn',
  'ar',
  'cl',
  'pe',
  'ro',
  'hu',
  'bg',
  'hr',
  'sk',
  'si',
  'lt',
  'lv',
  'ee',
  'is',
  'lu',
  'mt',
  'cy',
];

final _urlPattern = RegExp(
  r'''(?:(?:https?://|www\.)[^\s<>"']+|\b[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\.(?:''' +
      _tlds.join('|') +
      r''')\b(?::\d+)?(?:[/?#][^\s<>"']*)?)''',
  caseSensitive: false,
);

/// Splits [text] into plain and hyperlink segments.
///
/// Links without a scheme are normalised to `https://` in [LinkSegment.url].
List<LinkSegment> splitTextLinks(String text) {
  if (text.isEmpty) return const [];

  final segments = <LinkSegment>[];
  var cursor = 0;

  for (final match in _urlPattern.allMatches(text)) {
    // Never treat the domain part of an email address as a link.
    if (match.start > 0 && text[match.start - 1] == '@') continue;

    final trimmed = _trimTrailingPunctuation(match.group(0)!);
    if (trimmed.isEmpty) continue;

    final url = _normaliseUrl(trimmed);
    if (!_isWebUrl(url)) continue;

    final linkEnd = match.start + trimmed.length;
    if (linkEnd <= cursor) continue;

    if (match.start > cursor) {
      segments.add(LinkSegment(text.substring(cursor, match.start)));
    }
    segments.add(LinkSegment(trimmed, url: url));
    cursor = linkEnd;
  }

  if (cursor < text.length) {
    segments.add(LinkSegment(text.substring(cursor)));
  }
  return segments;
}

/// Adds `https://` when a recognised link has no scheme.
String _normaliseUrl(String value) {
  final lower = value.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return value;
  }
  return 'https://$value';
}

bool _isWebUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null && uri.hasScheme && uri.host.isNotEmpty;
}

String _trimTrailingPunctuation(String value) {
  var end = value.length;
  while (end > 0) {
    final char = value[end - 1];
    if ('.,!?;:*'.contains(char) || char == '"' || char == "'") {
      end--;
      continue;
    }
    if (char == ')' || char == ']' || char == '}') {
      final open = char == ')' ? '(' : (char == ']' ? '[' : '{');
      final candidate = value.substring(0, end);
      if (_count(candidate, char) > _count(candidate, open)) {
        end--;
        continue;
      }
    }
    break;
  }
  return value.substring(0, end);
}

int _count(String value, String char) {
  var count = 0;
  for (var i = 0; i < value.length; i++) {
    if (value[i] == char) count++;
  }
  return count;
}
