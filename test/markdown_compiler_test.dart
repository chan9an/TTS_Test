import 'package:flutter_test/flutter_test.dart';
import 'package:tts/core/markdown/markdown.dart';

void main() {
  const compiler = MarkdownCompiler();
  List<String> spoken(String md) =>
      compiler.compile(md).segments.map((s) => s.cleanSpokenText).toList();

  test('strips headings, emphasis, bullets and links', () {
    final doc = compiler.compile('''
# Big **Idea**

Read the [full report](https://example.com/x) now. It is *really* good!

- First **bold** point
* Second point
1. Ordered `code` item
> A quoted line.
''');
    expect(doc.segments.map((s) => s.cleanSpokenText), [
      'Big Idea',
      'Read the full report now.',
      'It is really good!',
      'First bold point',
      'Second point',
      'Ordered code item',
      'A quoted line.',
    ]);
    for (final s in doc.segments) {
      expect(s.cleanSpokenText, isNot(matches(RegExp(r'[#*\[\]`>]|\]\('))));
    }
    expect(doc.blocks.map((b) => b.kind), [
      BlockKind.heading,
      BlockKind.paragraph,
      BlockKind.bulletItem,
      BlockKind.bulletItem,
      BlockKind.orderedItem,
      BlockKind.quote,
    ]);
    expect(doc.blocks[4].ordinal, '1.');
  });

  test('segment indices are dense, deterministic and map to blocks', () {
    const md = '## A\nOne. Two.\n\n## B\nThree.';
    final a = compiler.compile(md);
    final b = compiler.compile(md);
    expect(a.segments, b.segments);
    for (var i = 0; i < a.segments.length; i++) {
      final s = a.segments[i];
      expect(s.segmentIndex, i);
      expect(a.blocks[s.blockIndex].segmentIndices, contains(i));
      expect(s.cachedAudioPath, isNull);
    }
  });

  test('tracks sections, headings and section navigation', () {
    final doc = compiler.compile('Intro.\n\n# One\nAlpha. Beta.\n\n## Two\nGamma.');
    expect(doc.hasHeadings, isTrue);
    expect(doc.segments.map((s) => s.sectionIndex), [-1, 0, 0, 0, 1, 1]);
    expect(doc.segments.map((s) => s.headingLevel), [0, 1, 0, 0, 2, 0]);
    expect(doc.headings.map((h) => (h.sectionIndex, h.level, h.text, h.segmentIndex)),
        [(0, 1, 'One', 1), (1, 2, 'Two', 4)]);

    expect(doc.nextSectionStart(0), 1);
    expect(doc.nextSectionStart(2), 4);
    expect(doc.nextSectionStart(4), isNull);
    expect(doc.previousSectionStart(3), 1); // restart current section
    expect(doc.previousSectionStart(1), isNull);
    expect(doc.previousSectionStart(5), 4);
  });

  test('hasHeadings is false without headings', () {
    final doc = compiler.compile('Just text. More text.');
    expect(doc.hasHeadings, isFalse);
    expect(doc.nextSectionStart(0), isNull);
    expect(doc.previousSectionStart(1), isNull);
  });

  test('sentence splitting respects abbreviations and decimals', () {
    expect(spoken('Dr. Smith paid 3.5 dollars, e.g. coins. Then left! Why? Yes.'),
        ['Dr. Smith paid 3.5 dollars, e.g. coins.', 'Then left!', 'Why?', 'Yes.']);
  });

  test('drops rules and table separators, speaks table cells', () {
    expect(spoken('Para.\n\n---\n\n| Name | Value |\n|---|:---:|\n| a | **b** |'),
        ['Para.', 'Name, Value', 'a, b']);
  });

  test('setext headings and lazy continuation', () {
    final doc = compiler.compile('Title\n=====\n- item starts\ncontinues here.');
    expect(doc.headings.single.text, 'Title');
    expect(doc.segments.last.cleanSpokenText, 'item starts continues here.');
  });

  test('escaped characters stay literal; snake_case is untouched', () {
    expect(spoken(r'Use my\_var and snake_case_name.'), ['Use my_var and snake_case_name.']);
  });

  test('long sentences are chunked within the segment limit', () {
    final long = List.filled(60, 'word word word,').join(' ');
    final segs = spoken(long);
    expect(segs.length, greaterThan(1));
    expect(segs.every((s) => s.length <= 350), isTrue);
    expect(segs.join(' ').replaceAll(RegExp(r'\s+'), ' '), long);
  });

  test('symbol-only input yields no segments', () {
    expect(compiler.compile('---\n\n***\n\n#\n\n- \n').segments, isEmpty);
  });
}
