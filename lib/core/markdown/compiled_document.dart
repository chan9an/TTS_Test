/// The visual kind of a [DisplayBlock].
enum BlockKind { heading, paragraph, bulletItem, orderedItem, quote, code }

/// One clean visual block for the reader. Its text is made of the sentences
/// listed in [segmentIndices], in order.
class DisplayBlock {
  DisplayBlock({
    required this.blockIndex,
    required this.kind,
    required List<int> segmentIndices,
    this.headingLevel = 0,
    this.indent = 0,
    this.ordinal,
  }) : segmentIndices = List.unmodifiable(segmentIndices);

  final int blockIndex;
  final BlockKind kind;
  final List<int> segmentIndices;

  /// 1–6 for [BlockKind.heading], otherwise 0.
  final int headingLevel;

  /// List nesting depth (0 = top level).
  final int indent;

  /// The display-only list marker for [BlockKind.orderedItem], such as `3.`.
  /// It is never spoken.
  final String? ordinal;
}

/// One spoken unit. [segmentIndex] is the shared playback cursor
/// (`sentenceIndex`).
class SentenceSegment {
  const SentenceSegment({
    required this.segmentIndex,
    required this.blockIndex,
    required this.headingLevel,
    required this.sectionIndex,
    required this.cleanSpokenText,
    this.cachedAudioPath,
  });

  final int segmentIndex;

  /// The [DisplayBlock] that renders this segment.
  final int blockIndex;

  /// 1–6 if this segment is a heading, otherwise 0.
  final int headingLevel;

  /// The index into [CompiledDocument.headings] of the section this segment
  /// belongs to, or -1 for text before the first heading.
  final int sectionIndex;

  /// The text sent to TTS and shown in the reader. It contains no Markdown
  /// syntax.
  final String cleanSpokenText;

  /// The path of the compressed audio for this segment, once generated.
  final String? cachedAudioPath;

  bool get isHeading => headingLevel > 0;

  @override
  bool operator ==(Object other) =>
      other is SentenceSegment &&
      other.segmentIndex == segmentIndex &&
      other.blockIndex == blockIndex &&
      other.headingLevel == headingLevel &&
      other.sectionIndex == sectionIndex &&
      other.cleanSpokenText == cleanSpokenText &&
      other.cachedAudioPath == cachedAudioPath;

  @override
  int get hashCode => Object.hash(segmentIndex, blockIndex, headingLevel,
      sectionIndex, cleanSpokenText, cachedAudioPath);

  @override
  String toString() =>
      'SentenceSegment($segmentIndex, h$headingLevel, s$sectionIndex, "$cleanSpokenText")';
}

/// An entry in the heading jump list.
class HeadingEntry {
  const HeadingEntry({
    required this.sectionIndex,
    required this.level,
    required this.text,
    required this.segmentIndex,
  });

  final int sectionIndex;
  final int level;
  final String text;

  /// The segment to jump to.
  final int segmentIndex;
}

/// The output of the Markdown compiler: display blocks, the flat sentence
/// list and the heading index.
class CompiledDocument {
  CompiledDocument({
    required List<DisplayBlock> blocks,
    required List<SentenceSegment> segments,
  })  : blocks = List.unmodifiable(blocks),
        segments = List.unmodifiable(segments),
        headings = List.unmodifiable([
          for (final s in segments)
            if (s.isHeading)
              HeadingEntry(
                sectionIndex: s.sectionIndex,
                level: s.headingLevel,
                text: s.cleanSpokenText,
                segmentIndex: s.segmentIndex,
              ),
        ]);

  final List<DisplayBlock> blocks;
  final List<SentenceSegment> segments;
  final List<HeadingEntry> headings;

  /// When false, the previous/next section controls are disabled.
  bool get hasHeadings => headings.isNotEmpty;

  /// The first heading after [currentSegment], or null if there is none.
  int? nextSectionStart(int currentSegment) {
    for (final h in headings) {
      if (h.segmentIndex > currentSegment) return h.segmentIndex;
    }
    return null;
  }

  /// The last heading before [currentSegment], or null if there is none.
  /// From the middle of a section this returns that section's own heading,
  /// which restarts the section.
  int? previousSectionStart(int currentSegment) {
    for (final h in headings.reversed) {
      if (h.segmentIndex < currentSegment) return h.segmentIndex;
    }
    return null;
  }
}
