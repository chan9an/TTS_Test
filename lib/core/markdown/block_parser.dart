import 'compiled_document.dart';

/// A Markdown block before inline cleaning and sentence splitting.
class RawBlock {
  RawBlock(this.kind, {this.headingLevel = 0, this.indent = 0, this.ordinal});

  final BlockKind kind;
  final int headingLevel;
  final int indent;
  final String? ordinal;
  final List<String> lines = [];
}

final _fence = RegExp(r'^ {0,3}(```|~~~)');
final _heading = RegExp(r'^ {0,3}(#{1,6})(?:\s+(.*?))?\s*#*\s*$');
final _setextH1 = RegExp(r'^ {0,3}=+\s*$');
final _setextH2 = RegExp(r'^ {0,3}-+\s*$');
final _rule = RegExp(r'^ {0,3}([-*_])( *\1){2,} *$');
final _bullet = RegExp(r'^(\s*)[-*+]\s+(?:\[[ xX]\]\s+)?(.*)$');
final _ordered = RegExp(r'^(\s*)(\d{1,9})[.)]\s+(.*)$');
final _quote = RegExp(r'^\s*>');
final _tableRow = RegExp(r'^\s*\|.*\|\s*$');
final _tableSeparator = RegExp(r'^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$');

/// Splits Markdown source into raw blocks, line by line and deterministically.
/// Bullet and number markers, quote markers, table pipes and fences are
/// removed here. Inline syntax is left for `cleanInline`.
List<RawBlock> parseBlocks(String markdown) {
  final lines = markdown.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final blocks = <RawBlock>[];
  RawBlock? open;
  String? fence;

  void flush() {
    if (open != null) blocks.add(open!);
    open = null;
  }

  for (final rawLine in lines) {
    final line = rawLine.replaceAll('\t', '    ');

    if (fence != null) {
      if (line.trimLeft().startsWith(fence)) {
        fence = null;
        flush();
      } else if (line.trim().isNotEmpty) {
        open!.lines.add(line.trim());
      }
      continue;
    }

    final fenceMatch = _fence.firstMatch(line);
    if (fenceMatch != null) {
      flush();
      fence = fenceMatch[1];
      open = RawBlock(BlockKind.code);
      continue;
    }

    if (line.trim().isEmpty) {
      flush();
      continue;
    }

    final paragraph = open?.kind == BlockKind.paragraph ? open : null;
    if (paragraph != null && _setextH1.hasMatch(line)) {
      open = RawBlock(BlockKind.heading, headingLevel: 1)..lines.addAll(paragraph.lines);
      flush();
      continue;
    }
    if (paragraph != null && _setextH2.hasMatch(line)) {
      open = RawBlock(BlockKind.heading, headingLevel: 2)..lines.addAll(paragraph.lines);
      flush();
      continue;
    }

    final heading = _heading.firstMatch(line);
    if (heading != null) {
      flush();
      blocks.add(RawBlock(BlockKind.heading, headingLevel: heading[1]!.length)
        ..lines.add(heading[2] ?? ''));
      continue;
    }

    if (_rule.hasMatch(line)) {
      flush();
      continue;
    }

    final bullet = _bullet.firstMatch(line);
    if (bullet != null) {
      flush();
      open = RawBlock(BlockKind.bulletItem, indent: bullet[1]!.length ~/ 2)
        ..lines.add(bullet[2]!);
      continue;
    }

    final ordered = _ordered.firstMatch(line);
    if (ordered != null) {
      flush();
      open = RawBlock(BlockKind.orderedItem,
          indent: ordered[1]!.length ~/ 2, ordinal: '${ordered[2]}.')
        ..lines.add(ordered[3]!);
      continue;
    }

    if (_quote.hasMatch(line)) {
      final text = line.replaceFirst(RegExp(r'^\s*(>\s?)+'), '');
      if (open?.kind != BlockKind.quote) {
        flush();
        open = RawBlock(BlockKind.quote);
      }
      if (text.trim().isNotEmpty) open!.lines.add(text);
      continue;
    }

    if (_tableRow.hasMatch(line)) {
      flush();
      if (_tableSeparator.hasMatch(line)) continue;
      final cells = line.trim().replaceAll(RegExp(r'^\||\|$'), '').split('|')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty);
      blocks.add(RawBlock(BlockKind.paragraph)..lines.add(cells.join(', ')));
      continue;
    }

    // Plain text continues the open paragraph, list item or quote (a lazy
    // continuation). Otherwise it starts a new paragraph.
    open ??= RawBlock(BlockKind.paragraph);
    open!.lines.add(line.trim());
  }
  flush();
  return blocks;
}
