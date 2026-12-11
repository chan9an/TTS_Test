import 'package:material_ui/material_ui.dart';

/// Shown after the voice engine killed the app. Names the native step that
/// was running and shows the app's own crash log lines, so the report can be
/// copied without adb.
class EngineCrashCard extends StatelessWidget {
  const EngineCrashCard({
    super.key,
    required this.step,
    required this.log,
    required this.onCopy,
    required this.onDismiss,
  });

  /// What the engine was doing, for example `speaking "Hello." with speaker 3`.
  final String step;

  /// Log lines, or null while they are still being read.
  final String? log;
  final VoidCallback onCopy;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final log = this.log;
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.report_outlined, color: scheme.onErrorContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('The voice engine closed the app',
                      style: text.titleMedium?.copyWith(color: scheme.onErrorContainer)),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  color: scheme.onErrorContainer,
                  tooltip: 'Dismiss',
                  onPressed: onDismiss,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: DefaultTextStyle.merge(
                style: text.bodyMedium?.copyWith(color: scheme.onErrorContainer),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('It was $step.'),
                    const SizedBox(height: 8),
                    if (log == null)
                      const LinearProgressIndicator()
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: SingleChildScrollView(
                          child: SelectableText(
                            log.isEmpty ? 'No engine log lines were kept.' : log,
                            style: text.bodySmall?.copyWith(fontFamily: 'monospace', color: scheme.onErrorContainer),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: log == null ? null : onCopy,
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy report'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
