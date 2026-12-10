import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for a one-line note. Returns the text (empty clears the note), or
/// null if cancelled.
Future<String?> showNoteDialog(BuildContext context, {String? initial}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _NoteDialog(initial: initial ?? ''),
  );
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, _text.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial.isEmpty ? 'Add note' : 'Edit note'),
      content: TextField(
        key: const Key('noteField'),
        controller: _text,
        autofocus: true,
        maxLines: 1,
        maxLength: 120,
        textInputAction: TextInputAction.done,
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\r\n]'))],
        onSubmitted: (_) => _save(),
        decoration: const InputDecoration(hintText: 'One line'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
