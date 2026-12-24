import 'package:flutter/material.dart';

import '../data/spot_notes_store.dart';

/// Открывает редактор личной заметки к месту.
Future<void> editSpotNote(BuildContext context, String spotId) async {
  final current = await SpotNotesStore.load(spotId);
  if (!context.mounted) return;
  final controller = TextEditingController(text: current ?? '');
  final hadNote = current != null && current.isNotEmpty;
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
  if (action == null) return;

  if (action == 'delete') {
    await SpotNotesStore.delete(spotId);
  } else {
    await SpotNotesStore.save(spotId, text);
  }
}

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

  @override
  void initState() {
    super.initState();
    SpotNotesStore.revision.addListener(_onRevisionChanged);
    _load();
  }

  @override
  void dispose() {
    SpotNotesStore.revision.removeListener(_onRevisionChanged);
    super.dispose();
  }

  void _onRevisionChanged() {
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

  Future<void> _edit() => editSpotNote(context, widget.spotId);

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
              onPressed: _loading ? null : _edit,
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
            'Сохрани здесь свои впечатления, адрес входа или что запомнить о месте. Заметка видна только тебе на этом устройстве.',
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
