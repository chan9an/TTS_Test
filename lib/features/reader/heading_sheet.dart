import 'package:material_ui/material_ui.dart';

import '../../core/haptics/haptic_service.dart';
import '../player/playback_controller.dart';

/// The heading jump list. The current section is highlighted.
Future<void> showHeadingSheet(
  BuildContext context, {
  required PlaybackController controller,
  required HapticService haptics,
}) {
  final document = controller.document;
  if (document == null) return Future.value();
  final cursor = controller.state.value.sentenceIndex;
  final currentSection = document.segments[cursor].sectionIndex;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Sections', style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final h in document.headings)
            ListTile(
              selected: h.sectionIndex == currentSection,
              contentPadding: EdgeInsets.only(left: 16.0 + 16.0 * (h.level - 1), right: 16),
              title: Text(h.text, maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () {
                haptics.lowTick();
                controller.jumpTo(h.segmentIndex);
                Navigator.pop(context);
              },
            ),
        ],
      ),
    ),
  );
}
