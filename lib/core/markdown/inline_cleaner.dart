/// Removes inline Markdown syntax so that it is never spoken or shown.
/// Keeps link labels, image alt text and emphasized words.
String cleanInline(String input) {
  // Protect backslash-escaped characters from the stripping below.
  final escaped = <String>[];
  var s = input.replaceAllMapped(RegExp(r'\\([\\`*_{}\[\]()#+\-.!|~>])'), (m) {
    escaped.add(m[1]!);
    return '\u{E000}${escaped.length - 1}\u{E001}';
  });

  s = s
      .replaceAllMapped(RegExp(r'`+([^`]*)`+'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\[[^\]]*\]'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'<((?:https?|mailto):[^>\s]+)>'), (m) => m[1]!)
      .replaceAll(RegExp(r'</?[A-Za-z][^>]*>'), '')
      .replaceAllMapped(RegExp(r'(\*\*\*|___)(.+?)\1'), (m) => m[2]!)
      .replaceAllMapped(RegExp(r'(\*\*|__)(.+?)\1'), (m) => m[2]!)
      .replaceAllMapped(RegExp(r'~~(.+?)~~'), (m) => m[1]!)
      .replaceAllMapped(
          RegExp(r'(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])'), (m) => m[1]!)
      .replaceAllMapped(
          RegExp(r'(?<![\w_])_(?!\s)(.+?)(?<!\s)_(?![\w_])'), (m) => m[1]!)
      // Unbalanced leftovers, such as `**Note:` without its closing `**`.
      .replaceAll(RegExp(r'\*+|__+|~~'), '');

  s = s.replaceAllMapped(RegExp('\u{E000}(\\d+)\u{E001}'),
      (m) => escaped[int.parse(m[1]!)]);

  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}
