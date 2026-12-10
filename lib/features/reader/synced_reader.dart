import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/haptics/haptic_service.dart';
import '../../core/markdown/markdown.dart';
import '../../core/ui/motion.dart';
import '../player/playback_controller.dart';

/// Renders the document's blocks with the active sentence highlighted, and
/// keeps that sentence in view.
///
/// Scrolling by hand pauses auto-scroll but never changes playback. A
/// "Sync to Voice" pill snaps back. Tapping a sentence jumps playback there.
class SyncedReader extends StatefulWidget {
  const SyncedReader({
    super.key,
    required this.document,
    required this.controller,
    required this.haptics,
  });

  final CompiledDocument document;
  final PlaybackController controller;
  final HapticService haptics;

  /// Where the active sentence settles, as a fraction of the viewport height.
  static const double revealAlignment = 0.3;

  static const Duration scrollDuration = Duration(milliseconds: 450);

  @override
  State<SyncedReader> createState() => _SyncedReaderState();
}

class _SyncedReaderState extends State<SyncedReader> {
  final ScrollController _scroll = ScrollController();
  late final List<GlobalKey> _blockKeys =
      List.generate(widget.document.blocks.length, (_) => GlobalKey());

  /// Each sentence's character range inside its block's text.
  late final List<TextRange> _ranges = _computeRanges();
  late final List<TapGestureRecognizer> _recognizers = [
    for (final s in widget.document.segments) TapGestureRecognizer()..onTap = () => _tapSentence(s.segmentIndex),
  ];
  bool _following = true;
  late int _active = widget.controller.state.value.sentenceIndex;

  @override
  void initState() {
    super.initState();
    widget.controller.state.addListener(_onPlayerState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(animate: false));
  }

  @override
  void dispose() {
    widget.controller.state.removeListener(_onPlayerState);
    for (final r in _recognizers) {
      r.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  List<TextRange> _computeRanges() {
    final ranges = List.filled(widget.document.segments.length, TextRange.empty);
    for (final block in widget.document.blocks) {
      var offset = 0;
      for (final i in block.segmentIndices) {
        final length = widget.document.segments[i].cleanSpokenText.length;
        ranges[i] = TextRange(start: offset, end: offset + length);
        offset += length + 1; // The joining space.
      }
    }
    return ranges;
  }

  void _onPlayerState() {
    final index = widget.controller.state.value.sentenceIndex;
    if (index == _active) return;
    setState(() => _active = index);
    if (_following) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _tapSentence(int index) {
    widget.haptics.lowTick();
    widget.controller.jumpTo(index);
    setState(() => _following = true);
  }

  void _syncToVoice() {
    widget.haptics.click();
    setState(() => _following = true);
    _reveal();
  }

  /// Scrolls the active sentence (not just its block) to [revealAlignment].
  void _reveal({bool animate = true}) {
    if (!mounted || !_scroll.hasClients || _active >= widget.document.segments.length) return;
    final segment = widget.document.segments[_active];
    final target = _blockKeys[segment.blockIndex].currentContext?.findRenderObject();
    if (target == null) return;
    final viewport = RenderAbstractViewport.maybeOf(target);
    if (viewport == null) return;

    Rect? rect;
    if (target is RenderParagraph) {
      final range = _ranges[_active];
      final boxes = target.getBoxesForSelection(TextSelection(baseOffset: range.start, extentOffset: range.end));
      if (boxes.isNotEmpty) {
        rect = boxes.map((b) => b.toRect()).reduce((a, b) => a.expandToInclude(b));
      }
    }
    final position = _scroll.position;
    final offset = viewport
        .getOffsetToReveal(target, SyncedReader.revealAlignment, rect: rect)
        .offset
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(offset);
    } else {
      _scroll.animateTo(offset, duration: SyncedReader.scrollDuration, curve: AppMotion.fallbackCurve);
    }
  }

  bool _onScrollStart(ScrollStartNotification n) {
    // Only a finger drag counts as manual: programmatic scrolls have no
    // drag details.
    if (n.dragDetails != null && _following) setState(() => _following = false);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollStartNotification>(
          onNotification: _onScrollStart,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final block in widget.document.blocks) _buildBlock(context, block)],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 16,
          child: Center(
            child: AnimatedSlide(
              offset: _following ? const Offset(0, 1.5) : Offset.zero,
              duration: const Duration(milliseconds: 250),
              curve: AppMotion.fallbackCurve,
              child: AnimatedOpacity(
                opacity: _following ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: _following,
                  child: PressScale(
                    child: FilledButton.tonalIcon(
                      onPressed: _syncToVoice,
                      icon: const Icon(Icons.my_location),
                      label: const Text('Sync to Voice'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBlock(BuildContext context, DisplayBlock block) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final baseStyle = switch (block.kind) {
      BlockKind.heading => switch (block.headingLevel) {
          1 => text.headlineSmall,
          2 => text.titleLarge,
          _ => text.titleMedium,
        },
      BlockKind.quote => text.bodyLarge?.copyWith(fontStyle: FontStyle.italic, color: scheme.onSurfaceVariant),
      BlockKind.code => text.bodyMedium?.copyWith(fontFamily: 'monospace'),
      _ => text.bodyLarge?.copyWith(height: 1.55),
    };

    final spans = <InlineSpan>[];
    for (final i in block.segmentIndices) {
      if (spans.isNotEmpty) spans.add(const TextSpan(text: ' '));
      final active = i == _active;
      spans.add(TextSpan(
        text: widget.document.segments[i].cleanSpokenText,
        recognizer: _recognizers[i],
        style: active ? TextStyle(backgroundColor: scheme.primaryContainer, color: scheme.onPrimaryContainer) : null,
      ));
    }
    final paragraph = Text.rich(TextSpan(children: spans), key: _blockKeys[block.blockIndex], style: baseStyle);

    final indent = 20.0 * block.indent;
    return Padding(
      padding: EdgeInsets.only(
        top: block.kind == BlockKind.heading ? 20 : 6,
        bottom: block.kind == BlockKind.heading ? 4 : 6,
      ),
      child: switch (block.kind) {
        BlockKind.bulletItem || BlockKind.orderedItem => Padding(
            padding: EdgeInsets.only(left: indent),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(block.ordinal ?? '•', style: baseStyle?.copyWith(color: scheme.onSurfaceVariant)),
                ),
                Expanded(child: paragraph),
              ],
            ),
          ),
        BlockKind.quote => Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: scheme.outlineVariant, width: 3))),
            child: paragraph,
          ),
        BlockKind.code => Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: paragraph,
          ),
        _ => paragraph,
      },
    );
  }
}
