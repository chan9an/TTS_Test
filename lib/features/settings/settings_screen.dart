import 'package:material_ui/material_ui.dart';

import '../../core/audio/kokoro_voice_catalog.dart';
import '../../core/database/database.dart';
import '../../core/haptics/haptic_service.dart';
import '../player/playback_controller.dart';

/// The Kokoro voice picker: 54 voices grouped by language.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.controller,
    required this.haptics,
  });

  final SettingsRepository settings;
  final PlaybackController controller;
  final HapticService haptics;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _selected;

  static final Map<String, List<KokoroVoice>> _groups = {
    for (final language in KokoroVoiceCatalog.all.map((v) => v.language).toSet())
      language: [
        for (final v in KokoroVoiceCatalog.all)
          if (v.language == language) v,
      ]..sort((a, b) => a.name.compareTo(b.name)),
  };

  @override
  void initState() {
    super.initState();
    widget.settings.selectedKokoroVoice().then((id) {
      if (mounted) setState(() => _selected = id);
    });
  }

  Future<void> _select(KokoroVoice voice) async {
    if (voice.id == _selected) return;
    await widget.haptics.click();
    setState(() => _selected = voice.id);
    await widget.settings.setSelectedKokoroVoice(voice.id);
    await widget.controller.reloadVoice();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Voice')),
      body: _selected == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 16),
              children: [
                for (final MapEntry(key: language, value: voices) in _groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                    child: Text(language,
                        style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
                  ),
                  for (final voice in voices)
                    ListTile(
                      selected: voice.id == _selected,
                      title: Text(voice.name),
                      subtitle: Text([
                        voice.isFemale ? 'Female' : 'Male',
                        if (voice.id == KokoroVoiceCatalog.defaultVoiceId) 'Default',
                      ].join(' · ')),
                      trailing: voice.id == _selected ? const Icon(Icons.check) : null,
                      onTap: () => _select(voice),
                    ),
                ],
              ],
            ),
    );
  }
}
