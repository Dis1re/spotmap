import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/photo_storage.dart';

/// Свои фото места: камера/галерея, локальное хранение, просмотр и удаление.
class SpotPhotoSection extends StatefulWidget {
  const SpotPhotoSection({super.key, required this.spotId});

  final String spotId;

  @override
  State<SpotPhotoSection> createState() => _SpotPhotoSectionState();
}

class _SpotPhotoSectionState extends State<SpotPhotoSection> {
  final _picker = ImagePicker();
  List<String> _paths = const [];
  bool _loading = true;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final paths = await PhotoStorage.list(widget.spotId);
    if (!mounted) return;
    setState(() {
      _paths = paths;
      _loading = false;
    });
  }

  Future<void> _addPhoto() async {
    if (_adding) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!kIsWeb)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Сделать фото'),
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(
                kIsWeb ? 'Выбрать фото' : 'Выбрать из галереи',
              ),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _adding = true);
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: kIsWeb ? 900 : 1600,
        maxHeight: kIsWeb ? 1600 : null,
        imageQuality: kIsWeb ? 68 : 82,
      );
      if (picked == null) return;
      final saved = await PhotoStorage.save(widget.spotId, picked);
      if (!mounted) return;
      if (saved == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                kIsWeb
                    ? 'Не удалось сохранить фото: возможно, файл слишком большой или закончилось место в браузере.'
                    : 'Не удалось сохранить фото.',
              ),
            ),
          );
        return;
      }
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Не удалось добавить фото: $error')),
        );
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _openPhoto(String path) async {
    final bytes = await PhotoStorage.loadBytes(path);
    if (bytes == null || !mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          height: 520,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Удалить',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await PhotoStorage.delete(path);
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                        await _load();
                      },
                      icon: const Icon(Icons.delete_outline),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Закрыть',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!PhotoStorage.isSupported) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Мои фото',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _adding ? null : _addPhoto,
              icon: _adding
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_a_photo_outlined, size: 18),
              label: const Text('Добавить'),
            ),
          ],
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else if (_paths.isEmpty)
          Text(
            'Добавь селфи или фото места — они останутся на телефоне.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _paths.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final path = _paths[index];
                return GestureDetector(
                  onTap: () => _openPhoto(path),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 92,
                      height: 92,
                      child: FutureBuilder<Uint8List?>(
                        future: PhotoStorage.loadBytes(path),
                        builder: (context, snapshot) {
                          final bytes = snapshot.data;
                          if (bytes == null) {
                            return Container(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: Icon(
                                Icons.photo_outlined,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            );
                          }
                          return Image.memory(bytes, fit: BoxFit.cover);
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
