import 'package:material_ui/material_ui.dart';

/// Shown while Kokoro model files are missing. Lists what's missing and offers
/// an in-app import from a folder the user picks (see SETUP_MODELS.md).
class ModelSetupBanner extends StatelessWidget {
  const ModelSetupBanner({
    super.key,
    required this.missing,
    required this.importing,
    required this.onImport,
    required this.onRecheck,
    required this.onDismiss,
  });

  final List<String> missing;

  /// True while files are being copied. Disables the buttons.
  final bool importing;
  final VoidCallback onImport;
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
                  onPressed: importing ? null : onDismiss,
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
                    const Text('Copy the kokoro-multi-lang-v1_0 folder into Download on this phone, '
                        'then import it. Missing:'),
                    const SizedBox(height: 4),
                    for (final file in missing)
                      Text('•  $file', style: const TextStyle(fontFamily: 'monospace')),
                    if (importing) ...[
                      const SizedBox(height: 8),
                      const Text('Copying about 350 MB. This can take a minute.'),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(onPressed: importing ? null : onRecheck, child: const Text('Check again')),
                  FilledButton.tonalIcon(
                    onPressed: importing ? null : onImport,
                    icon: importing
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.folder_open),
                    label: const Text('Import Kokoro folder'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
