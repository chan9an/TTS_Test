import 'package:material_ui/material_ui.dart';

/// Shown while Kokoro model files are missing. It lists what's missing and
/// where to put it (see SETUP_MODELS.md).
class ModelSetupBanner extends StatelessWidget {
  const ModelSetupBanner({
    super.key,
    required this.missing,
    required this.directory,
    required this.onRecheck,
    required this.onDismiss,
  });

  final List<String> missing;
  final String directory;
  final VoidCallback onRecheck;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.record_voice_over_outlined, color: scheme.onTertiaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Voice model not installed',
                      style: text.titleMedium?.copyWith(color: scheme.onTertiaryContainer)),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  color: scheme.onTertiaryContainer,
                  tooltip: 'Dismiss',
                  onPressed: onDismiss,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: DefaultTextStyle.merge(
                style: text.bodyMedium?.copyWith(color: scheme.onTertiaryContainer),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Copy these from kokoro-multi-lang-v1_0 to the phone:'),
                    const SizedBox(height: 4),
                    for (final file in missing)
                      Text('•  $file', style: const TextStyle(fontFamily: 'monospace')),
                    const SizedBox(height: 8),
                    SelectableText(directory, style: const TextStyle(fontFamily: 'monospace')),
                    const SizedBox(height: 4),
                    const Text('See SETUP_MODELS.md for the adb commands.'),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onRecheck, child: const Text('Check again')),
            ),
          ],
        ),
      ),
    );
  }
}
