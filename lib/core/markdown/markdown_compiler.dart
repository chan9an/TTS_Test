import 'block_parser.dart';
import 'compiled_document.dart';
import 'inline_cleaner.dart';
import 'sentence_splitter.dart';

/// Compiles pasted Markdown into display blocks and a flat, deterministic
/// list of [SentenceSegment]s. The same input always gives the same indices.
class MarkdownCompiler {
  const MarkdownCompiler();

  CompiledDocument compile(String markdown) {
    final blocks = <DisplayBlock>[];
    final segments = <SentenceSegment>[];
    var sectionIndex = -1;

    for (final raw in parseBlocks(markdown)) {
      final isHeading = raw.kind == BlockKind.heading;
      final List<String> pieces;
      if (isHeading) {
        // A heading is always exactly one segment, so it maps one-to-one to
        // a jump-list entry.
        final text = cleanInline(raw.lines.join(' '));
        pieces = hasSpeakableText(text) ? [text] : const [];
      } else if (raw.kind == BlockKind.code) {
        pieces = [
          for (final line in raw.lines) ...splitSentences(cleanInline(line)),
        ];
      } else {
        pieces = splitSentences(cleanInline(raw.lines.join(' ')));
      }
      if (pieces.isEmpty) continue;

      if (isHeading) sectionIndex++;
      final blockIndex = blocks.length;
      final indices = <int>[];
      for (final text in pieces) {
        indices.add(segments.length);
        segments.add(SentenceSegment(
          segmentIndex: segments.length,
          blockIndex: blockIndex,
          headingLevel: raw.headingLevel,
          sectionIndex: sectionIndex,
          cleanSpokenText: text,
        ));
      }
      blocks.add(DisplayBlock(
        blockIndex: blockIndex,
        kind: raw.kind,
        segmentIndices: indices,
        headingLevel: raw.headingLevel,
        indent: raw.indent,
        ordinal: raw.ordinal,
      ));
    }
    return CompiledDocument(blocks: blocks, segments: segments);
  }
}
