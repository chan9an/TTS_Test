import 'package:material_ui/material_ui.dart';

import '../../core/database/database.dart';
import '../../core/haptics/haptic_service.dart';
import '../../core/ui/tabular.dart';
import '../player/playback_controller.dart';
import 'note_dialog.dart';

/// The current item's markers. Tap one to jump there. Tap the note icon to
/// add or edit its one-line note, or the delete icon to remove the marker.
Future<void> showMarkersSheet(
  BuildContext context, {
  required PlaybackController controller,
  required MarkerRepository markers,
  required HapticService haptics,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.95,
      builder: (context, scroll) =>
          _MarkersList(controller: controller, markers: markers, haptics: haptics, scroll: scroll),
    ),
  );
}

class _MarkersList extends StatefulWidget {
  const _MarkersList({
    required this.controller,
    required this.markers,
    required this.haptics,
    required this.scroll,
  });

  final PlaybackController controller;
  final MarkerRepository markers;
  final HapticService haptics;
  final ScrollController scroll;

  @override
  State<_MarkersList> createState() => _MarkersListState();
}

class _MarkersListState extends State<_MarkersList> {
  List<Marker>? _markers;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final itemId = widget.controller.state.value.itemId;
    if (itemId == null) return;
    final markers = await widget.markers.forItem(itemId);
    if (mounted) setState(() => _markers = markers);
  }

  Future<void> _jump(Marker marker) async {
    await widget.haptics.lowTick();
    await widget.controller.jumpTo(marker.sentenceIndex);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _editNote(Marker marker) async {
    final note = await showNoteDialog(context, initial: marker.note);
    if (note == null) return;
    await widget.markers.updateNote(marker.id, note);
    await widget.haptics.click();
    await _reload();
  }

  Future<void> _delete(Marker marker) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove marker at sentence ${marker.sentenceIndex + 1}?'),
        content: Text(marker.note == null ? 'This cannot be undone.' : 'Its note is removed too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.markers.delete(marker.id);
    await widget.haptics.click();
    await _reload();
  }

  String _timestamp(BuildContext context, DateTime t) {
    final l = MaterialLocalizations.of(context);
    return '${l.formatShortDate(t)}, ${l.formatTimeOfDay(TimeOfDay.fromDateTime(t))}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final markers = _markers;
    final segments = widget.controller.document?.segments ?? const [];
    if (markers == null) return const Center(child: CircularProgressIndicator());
    return CustomScrollView(
      controller: widget.scroll,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Markers', style: theme.textTheme.titleLarge),
          ),
        ),
        if (markers.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'No markers yet. Tap the bookmark while listening, here or in the notification.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: markers.length,
            itemBuilder: (context, i) {
              final m = markers[i];
              final preview = m.sentenceIndex < segments.length ? segments[m.sentenceIndex].cleanSpokenText : '';
              return ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                leading: Text('${m.sentenceIndex + 1}',
                    style: theme.textTheme.labelLarge.tabular.copyWith(color: theme.colorScheme.tertiary)),
                title: Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  [if (m.note != null) m.note!, _timestamp(context, m.createdAt)].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(m.note == null ? Icons.note_add_outlined : Icons.edit_note),
                      tooltip: m.note == null ? 'Add note' : 'Edit note',
                      onPressed: () => _editNote(m),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Remove marker',
                      onPressed: () => _delete(m),
                    ),
                  ],
                ),
                onTap: () => _jump(m),
              );
            },
          ),
        SliverPadding(padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 16)),
      ],
    );
  }
}
