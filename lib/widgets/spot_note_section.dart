import 'package:flutter/material.dart';

import '../data/spot_notes_store.dart';

/// Личная заметка пользователя к месту.
class SpotNoteSection extends StatefulWidget {
  const SpotNoteSection({super.key, required this.spotId});

  final String spotId;

  @override
  State<SpotNoteSection> createState() => _SpotNoteSectionState();
}

class _SpotNoteSectionState extends State<SpotNoteSection> {
  String? _note;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final note = await SpotNotesStore.load(widget.spotId);
    if (!mounted) return;
    setState(() {
      _note = note;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    if (_saving) return;
    final controller = TextEditingController(text: _note ?? '');
    final hadNote = _note != null && _note!.isNotEmpty;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Моя заметка'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 5,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Например: тут красивый вид на пруд…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          if (hadNote)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('delete'),
              child: const Text('Удалить'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('save'),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    final text = controller.text.trim();
    controller.dispose();
    if (action == null || !mounted) return;

    setState(() => _saving = true);
    try {
      if (action == 'delete') {
        await SpotNotesStore.delete(widget.spotId);
        if (mounted) setState(() => _note = null);
      } else {
        await SpotNotesStore.save(widget.spotId, text);
        if (mounted) setState(() => _note = text.isEmpty ? null : text);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = _note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Моя заметка',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _loading || _saving ? null : _edit,
              icon: const Icon(Icons.edit_note_outlined, size: 18),
              label: Text(note == null ? 'Добавить' : 'Изменить'),
            ),
          ],
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else if (note == null)
          Text(
            'Сохрани здесь свои впечатления, адрес входа или что запомнить о месте.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(note, style: theme.textTheme.bodyMedium),
          ),
      ],
    );
  }
}
