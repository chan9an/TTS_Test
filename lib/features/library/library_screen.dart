import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/config/app_config.dart';
import '../../core/database/database.dart';
import '../../core/ui/tabular.dart';
import '../reader/reader_screen.dart';
import '../settings/settings_screen.dart';
import 'add_item_screen.dart';
import 'engine_crash_card.dart';
import 'model_setup_banner.dart';

/// Saved items, newest first, with reading progress.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.services});

  final AppServices services;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<ItemSummary>? _items;
  late List<String> _modelProblems = widget.services.modelFiles.problems();
  bool _bannerDismissed = false;
  bool _importingModels = false;
  late String? _engineCrash = widget.services.modelFiles.lastEngineCrash();
  String? _engineLog;

  @override
  void initState() {
    super.initState();
    _reload();
    if (_engineCrash != null) _readEngineLog();
  }

  Future<void> _readEngineLog() async {
    String log;
    try {
      log = await widget.services.modelImporter.nativeLog();
    } on PlatformException catch (e) {
      log = 'Could not read the log: ${e.message ?? e.code}';
    }
    if (mounted) setState(() => _engineLog = log);
  }

  Future<void> _copyEngineReport() async {
    await Clipboard.setData(ClipboardData(text: 'It was $_engineCrash.\n\n$_engineLog'));
    await widget.services.haptics.click();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report copied')));
  }

  void _dismissEngineCrash() {
    widget.services.modelFiles.clearEngineCrash();
    setState(() => _engineCrash = null);
  }

  Future<void> _reload() async {
    final items = await widget.services.items.list();
    if (mounted) setState(() => _items = items);
  }

  void _recheckModels() => setState(() => _modelProblems = widget.services.modelFiles.problems());

  /// Asks for the folder's location, then opens the picker inside it.
  Future<void> _importFromPath() async {
    final path = await showDialog<String>(context: context, builder: (_) => const _FolderPathDialog());
    if (path != null && mounted) await _importModels(startPath: path);
  }

  /// Lets the user pick the Kokoro folder and copies it into app storage.
  Future<void> _importModels({String? startPath}) async {
    final services = widget.services;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _importingModels = true);
    String? problem;
    try {
      final copied = await services.modelImporter.importFolder(services.modelFiles, startPath: startPath);
      if (copied == null) return; // Picker cancelled.
      if (copied.isEmpty) problem = 'No Kokoro files in that folder. Pick kokoro-multi-lang-v1_0 itself.';
    } on PlatformException catch (e) {
      problem = 'Import failed: ${e.message ?? e.code}';
    } finally {
      if (mounted) {
        setState(() => _importingModels = false);
        _recheckModels();
      }
    }
    if (!mounted) return;
    if (problem == null && _modelProblems.isNotEmpty) {
      problem = 'Some model files are missing or damaged. See the list.';
    }
    if (problem == null) {
      await services.haptics.click();
      messenger.showSnackBar(const SnackBar(content: Text('Voice model installed')));
    } else {
      await services.haptics.doublePulse();
      messenger.showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  Future<void> _open(int itemId) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ReaderScreen(services: widget.services, itemId: itemId)),
    );
    await _reload();
  }

  Future<void> _add() async {
    final id = await Navigator.push(
      context,
      MaterialPageRoute<int>(
        fullscreenDialog: true,
        builder: (_) => AddItemScreen(items: widget.services.items, haptics: widget.services.haptics),
      ),
    );
    await _reload();
    if (id != null && mounted) await _open(id);
  }

  Future<void> _delete(ItemSummary item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${item.title}"?'),
        content: const Text('This removes its text, cached audio, reading position and markers.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    final services = widget.services;
    await services.haptics.click();
    if (services.controller.state.value.itemId == item.id) await services.controller.close();
    await services.items.delete(item.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final showBanner = _modelProblems.isNotEmpty && !_bannerDismissed;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName),
        actions: [
          IconButton(
            icon: const Icon(Icons.record_voice_over_outlined),
            tooltip: 'Voice',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => SettingsScreen(
                  settings: widget.services.settings,
                  controller: widget.services.controller,
                  haptics: widget.services.haptics,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.content_paste),
        label: const Text('Paste'),
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                if (_engineCrash case final step?)
                  SliverToBoxAdapter(
                    child: EngineCrashCard(
                      step: step,
                      log: _engineLog,
                      onCopy: _copyEngineReport,
                      onDismiss: _dismissEngineCrash,
                    ),
                  ),
                if (showBanner)
                  SliverToBoxAdapter(
                    child: ModelSetupBanner(
                      problems: _modelProblems,
                      importing: _importingModels,
                      onImport: _importModels,
                      onImportFromPath: _importFromPath,
                      onRecheck: _recheckModels,
                      onDismiss: () => setState(() => _bannerDismissed = true),
                    ),
                  ),
                if (items.isEmpty)
                  const SliverFillRemaining(hasScrollBody: false, child: _EmptyState())
                else
                  SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) => _ItemTile(
                      item: items[i],
                      onOpen: () => _open(items[i].id),
                      onDelete: () => _delete(items[i]),
                    ),
                  ),
                // Room for the FAB and the system navigation bar.
                SliverPadding(padding: EdgeInsets.only(bottom: 96 + bottomInset)),
              ],
            ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.onOpen, required this.onDelete});

  final ItemSummary item;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final position = item.sentenceIndex + 1;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Expanded(
              child: LinearProgressIndicator(
                value: position / item.sentenceCount,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Text('$position / ${item.sentenceCount}', style: theme.textTheme.labelMedium.tabular),
          ],
        ),
      ),
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: 'Delete',
        onPressed: onDelete,
      ),
      onTap: onOpen,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.article_outlined, size: 48, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text('Nothing to listen to yet', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Tap Paste to add a Markdown summary.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Asks where the `kokoro-multi-lang-v1_0` folder is, as a path such as
/// `/storage/emulated/0/My github/kokoro-multi-lang-v1_0`.
class _FolderPathDialog extends StatefulWidget {
  const _FolderPathDialog();

  @override
  State<_FolderPathDialog> createState() => _FolderPathDialogState();
}

class _FolderPathDialogState extends State<_FolderPathDialog> {
  final _controller = TextEditingController(text: '/storage/emulated/0/');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Kokoro folder location'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('modelPathField'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: const InputDecoration(labelText: 'Folder path'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          const Text('The folder picker opens there. Tap "Use this folder" to confirm.'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Open')),
      ],
    );
  }
}
