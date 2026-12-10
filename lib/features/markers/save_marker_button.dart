import 'package:material_ui/material_ui.dart';

import '../../core/haptics/haptic_service.dart';
import '../player/playback_controller.dart';

/// The in-app twin of the notification's one-tap "Save marker".
class SaveMarkerButton extends StatelessWidget {
  const SaveMarkerButton({super.key, required this.controller, required this.haptics});

  final PlaybackController controller;
  final HapticService haptics;

  Future<void> _save(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final marker = await controller.saveMarker();
    if (marker == null) return;
    await haptics.thud();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Marker saved at sentence ${marker.sentenceIndex + 1}')));
  }

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        icon: const Icon(Icons.bookmark_add_outlined),
        tooltip: 'Save marker',
        onPressed: () => _save(context),
      );
}
