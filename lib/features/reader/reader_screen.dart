import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../markers/markers_sheet.dart';
import '../markers/save_marker_button.dart';
import '../player/player_controls.dart';
import 'heading_sheet.dart';
import 'synced_reader.dart';

/// Opens an item in the shared player. The synced reader fills the screen and
/// the controls sit in the thumb zone.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.services, required this.itemId});

  final AppServices services;
  final int itemId;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  late final Future<void> _opening = widget.services.controller.state.value.itemId == widget.itemId
      ? Future.value()
      : widget.services.controller.open(widget.itemId);

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    final controller = services.controller;
    return FutureBuilder<void>(
      future: _opening,
      builder: (context, snapshot) {
        final document = controller.document;
        if (snapshot.hasError) {
          return Scaffold(appBar: AppBar(), body: Center(child: Text('Could not open: ${snapshot.error}')));
        }
        if (snapshot.connectionState != ConnectionState.done || document == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(controller.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                icon: const Icon(Icons.toc),
                tooltip: 'Sections',
                onPressed: document.hasHeadings
                    ? () => showHeadingSheet(context, controller: controller, haptics: services.haptics)
                    : null,
              ),
              IconButton(
                icon: const Icon(Icons.bookmarks_outlined),
                tooltip: 'Markers',
                onPressed: () => showMarkersSheet(
                  context,
                  controller: controller,
                  markers: services.markers,
                  haptics: services.haptics,
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: SyncedReader(document: document, controller: controller, haptics: services.haptics),
              ),
              PlayerControls(
                controller: controller,
                haptics: services.haptics,
                trailing: SaveMarkerButton(controller: controller, haptics: services.haptics),
              ),
            ],
          ),
        );
      },
    );
  }
}
