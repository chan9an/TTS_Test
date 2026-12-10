/// The longest segment sent to Kokoro in one piece. Longer sentences are
/// split at clause boundaries so each one stays inside the model's context.
const int maxSegmentChars = 350;

const Set<String> _abbreviations = {
  'mr', 'mrs', 'ms', 'dr', 'prof', 'sr', 'jr', 'st', 'vs', 'etc', 'e.g',
  'i.e', 'fig', 'no', 'approx', 'inc', 'ltd', 'co', 'u.s', 'a.m', 'p.m',
};

final RegExp _terminator = RegExp('[.!?\u2026]+["\'\u201D\u2019)\\]]*(?=\\s|\$)');
final RegExp _wordBefore = RegExp(r'([A-Za-z.]+)\.$');
final RegExp _hasSpeakable = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// Splits clean text into sentences deterministically. Pieces with no letter
/// or digit are dropped.
List<String> splitSentences(String text) {
  final sentences = <String>[];
  var start = 0;
  for (final m in _terminator.allMatches(text)) {
    if (!_isSentenceEnd(text, m)) continue;
    sentences.add(text.substring(start, m.end));
    start = m.end;
  }
  sentences.add(text.substring(start));
  return [
    for (final s in sentences)
      for (final piece in chunkLong(s.trim()))
        if (hasSpeakableText(piece)) piece,
  ];
}

/// Whether [text] contains at least one letter or digit.
bool hasSpeakableText(String text) => _hasSpeakable.hasMatch(text);

bool _isSentenceEnd(String text, RegExpMatch m) {
  final rest = text.substring(m.end).trimLeft();
  if (rest.isNotEmpty) {
    final next = rest[0];
    if (next != next.toUpperCase()) {
      return false; // The next word is lowercase: "approx. ten".
    }
  }
  if (!m[0]!.startsWith('.') || m[0]!.startsWith('..')) return true;
  final word = _wordBefore.firstMatch(text.substring(0, m.start + 1));
  if (word == null) return true;
  final token = word[1]!.toLowerCase();
  if (_abbreviations.contains(token)) return false;
  return token.length != 1 || !RegExp('[a-z]').hasMatch(token); // "J."
}

/// Splits [text] into pieces no longer than [maxSegmentChars]. It prefers
/// clause punctuation, then spaces.
List<String> chunkLong(String text) {
  final pieces = <String>[];
  var rest = text;
  while (rest.length > maxSegmentChars) {
    final window = rest.substring(0, maxSegmentChars);
    var cut = _lastBoundary(window, RegExp(r'[,;:\u2014]\s'));
    if (cut < maxSegmentChars ~/ 2) cut = window.lastIndexOf(' ');
    if (cut <= 0) cut = maxSegmentChars - 1;
    pieces.add(rest.substring(0, cut + 1).trim());
    rest = rest.substring(cut + 1).trim();
  }
  if (rest.isNotEmpty) pieces.add(rest);
  return pieces;
}

int _lastBoundary(String window, RegExp boundary) {
  var last = -1;
  for (final m in boundary.allMatches(window)) {
    last = m.start;
  }
  return last;
}
