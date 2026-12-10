import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/config/app_config.dart';
import '../../core/database/database.dart';
import '../../core/ui/tabular.dart';
import '../reader/reader_screen.dart';
import '../settings/settings_screen.dart';
import 'add_item_screen.dart';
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
  late List<String> _missingModels = widget.services.modelFiles.missing();
  bool _bannerDismissed = false;
  bool _importingModels = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await widget.services.items.list();
    if (mounted) setState(() => _items = items);
  }

  void _recheckModels() => setState(() => _missingModels = widget.services.modelFiles.missing());

  /// Lets the user pick the Kokoro folder and copies it into app storage.
  Future<void> _importModels() async {
    final services = widget.services;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _importingModels = true);
    String? problem;
    try {
      final copied = await services.modelImporter.importFolder(services.modelFiles);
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
    if (problem == null && _missingModels.isNotEmpty) {
      problem = 'Still missing: ${_missingModels.join(', ')}';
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
    final showBanner = _missingModels.isNotEmpty && !_bannerDismissed;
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
                if (showBanner)
                  SliverToBoxAdapter(
                    child: ModelSetupBanner(
                      missing: _missingModels,
                      importing: _importingModels,
                      onImport: _importModels,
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
