import 'package:material_ui/material_ui.dart';

import '../../core/database/database.dart';
import '../../core/haptics/haptic_service.dart';

/// Paste-and-save: an optional title plus Markdown. Pops with the new item's
/// id.
class AddItemScreen extends StatefulWidget {
  const AddItemScreen({super.key, required this.items, required this.haptics});

  final ItemRepository items;
  final HapticService haptics;

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final _title = TextEditingController();
  final _markdown = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _markdown.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _title.dispose();
    _markdown.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final id = await widget.items.create(_markdown.text, title: _title.text);
      await widget.haptics.click();
      if (mounted) Navigator.pop(context, id);
    } on ArgumentError {
      await widget.haptics.doublePulse();
      setState(() {
        _saving = false;
        _error = 'There is nothing to read in this text.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = !_saving && _markdown.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Cancel',
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('New item'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(onPressed: canSave ? _save : null, child: const Text('Save')),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            children: [
              TextField(
                controller: _title,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Title (optional)',
                  helperText: 'Leave blank to use the first heading',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: TextField(
                  key: const Key('markdownField'),
                  controller: _markdown,
                  expands: true,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    labelText: 'Paste Markdown',
                    alignLabelWithHint: true,
                    errorText: _error,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
