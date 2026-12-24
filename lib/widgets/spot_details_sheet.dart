import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/spot.dart';
import '../models/spot_details.dart';
import 'spot_note_section.dart';
import 'spot_photo_section.dart';

class SpotDetailsSheet extends StatelessWidget {
  const SpotDetailsSheet({
    super.key,
    required this.spot,
    required this.distanceMeters,
    required this.visited,
    required this.hasCustomLocation,
    required this.onToggleVisited,
    required this.onCorrectLocation,
    this.details,
  });

  final Spot spot;
  final double? distanceMeters;
  final bool visited;
  final bool hasCustomLocation;
  final Future<void> Function() onToggleVisited;
  final VoidCallback onCorrectLocation;
  final SpotDetails? details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = spot.category;
    final images = details?.allImages ?? const <SpotImage>[];
    final fact = details?.fact;
    final description = spot.description;
    final factDiffersFromDescription =
        fact != null && description != null && fact.trim() != description.trim();
    final showDescription =
        description != null && (fact == null || !factDiffersFromDescription);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: category.color,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(category.icon, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spot.name,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        category.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (visited)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Icon(
                      Icons.check_circle,
                      color: Color(0xFF2E7D32),
                      size: 28,
                    ),
                  ),
                IconButton(
                  tooltip: 'Действия',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showActions(context),
                  icon: const Icon(Icons.more_vert),
                ),
              ],
            ),
            if (images.isNotEmpty) ...[
              const SizedBox(height: 14),
              _PhotoGallery(images: images),
            ],
            if (fact != null && (description == null || factDiffersFromDescription)) ...[
              const SizedBox(height: 16),
              _FactCard(text: fact),
            ],
            if (showDescription) ...[
              const SizedBox(height: 16),
              Text(description, style: theme.textTheme.bodyMedium),
            ],
            if (details?.history != null) ...[
              const SizedBox(height: 16),
              Text(
                'История',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(details!.history!, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 18),
            SpotNoteSection(spotId: spot.id),
            const SizedBox(height: 18),
            SpotPhotoSection(spotId: spot.id),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InfoChip(
                  icon: Icons.near_me_outlined,
                  label: _distanceLabel(),
                ),
                if (details?.address != null)
                  _InfoChip(
                    icon: Icons.place_outlined,
                    label: details!.address!,
                  ),
                if (hasCustomLocation)
                  const _InfoChip(
                    icon: Icons.edit_location_alt_outlined,
                    label: 'Положение исправлено',
                  ),
                if (details == null ||
                    (fact == null &&
                        details?.history == null &&
                        images.isEmpty))
                  const _InfoChip(
                    icon: Icons.info_outline,
                    label: 'Открытые данные OSM',
                  ),
              ],
            ),
            if (details?.openingHours != null || details?.phone != null || details?.website != null) ...[
              const SizedBox(height: 12),
              if (details?.openingHours != null)
                _ContactRow(
                  icon: Icons.schedule_outlined,
                  text: details!.openingHours!,
                ),
              if (details?.phone != null)
                _ContactRow(
                  icon: Icons.phone_outlined,
                  text: details!.phone!,
                  onTap: () => launchUrl(
                    Uri(scheme: 'tel', path: details!.phone!),
                  ),
                ),
              if (details?.website != null)
                _ContactRow(
                  icon: Icons.language_outlined,
                  text: _prettyUrl(details!.website!),
                  onTap: () => launchUrl(
                    Uri.parse(_normalizeUrl(details!.website!)),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
            ],
            if (details?.wikipediaUrl != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(details!.wikipediaUrl!),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Читать в Wikipedia'),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => unawaited(onToggleVisited()),
                style: FilledButton.styleFrom(
                  backgroundColor: visited ? theme.colorScheme.error : null,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: Icon(visited ? Icons.undo : Icons.check_circle_outline),
                label: Text(visited ? 'Снять отметку' : 'Отметить посещение'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showActions(BuildContext context) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Что сделать?',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_location_alt_outlined),
              title: const Text('Исправить положение'),
              subtitle: const Text('Указать точное место на карте'),
              onTap: () => Navigator.of(sheetContext).pop('location'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note_outlined),
              title: const Text('Моя заметка'),
              subtitle: const Text('Добавить или изменить личный текст'),
              onTap: () => Navigator.of(sheetContext).pop('note'),
            ),
            ListTile(
              leading: const Icon(Icons.add_a_photo_outlined),
              title: const Text('Мои фото'),
              subtitle: const Text('Сделать фото или выбрать из галереи'),
              onTap: () => Navigator.of(sheetContext).pop('photo'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'location':
        Navigator.of(context).pop();
        onCorrectLocation();
      case 'note':
        await editSpotNote(context, spot.id);
      case 'photo':
        await addSpotPhoto(context, spot.id);
    }
  }

  String _distanceLabel() {
    if (distanceMeters == null) return 'Расстояние неизвестно';
    return 'До места ${_formatDistance(distanceMeters!)}';
  }

  String _formatDistance(double meters) {
    final value = meters < 0 ? 0 : meters;
    if (value < 1000) return '${value.round()} м';
    return '${(value / 1000).toStringAsFixed(1)} км';
  }

  String _normalizeUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://$trimmed';
  }

  String _prettyUrl(String url) {
    return _normalizeUrl(url)
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'/$'), '');
  }
}

class _FactCard extends StatelessWidget {
  const _FactCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lightbulb_outline,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Факт',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 3),
                Text(text, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoGallery extends StatefulWidget {
  const _PhotoGallery({required this.images});

  final List<SpotImage> images;

  @override
  State<_PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<_PhotoGallery> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final images = widget.images;
    final current = images[_index.clamp(0, images.length - 1)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 210,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ScrollConfiguration(
                  behavior: const _GalleryScrollBehavior(),
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: images.length,
                    onPageChanged: (value) => setState(() => _index = value),
                    itemBuilder: (context, index) {
                      final image = images[index];
                      return GestureDetector(
                        onTap: () => _openFullscreen(context, index),
                        child: CachedNetworkImage(
                          imageUrl: image.url,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          errorWidget: (_, _, _) => Container(
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (images.length > 1)
                  Positioned(
                    left: 8,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _GalleryArrow(
                        icon: Icons.chevron_left,
                        tooltip: 'Предыдущее фото',
                        onTap: () => _goTo(_index - 1),
                      ),
                    ),
                  ),
                if (images.length > 1)
                  Positioned(
                    right: 8,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _GalleryArrow(
                        icon: Icons.chevron_right,
                        tooltip: 'Следующее фото',
                        onTap: () => _goTo(_index + 1),
                      ),
                    ),
                  ),
                if (images.length > 1)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_index + 1} / ${images.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                if (images.length > 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < images.length; i++)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _goTo(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 8,
                              ),
                              child: Container(
                                width: i == _index ? 16 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: i == _index
                                      ? Colors.white
                                      : Colors.white60,
                                  borderRadius: BorderRadius.circular(3),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x55000000),
                                      blurRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (current.caption != null) ...[
          const SizedBox(height: 6),
          Text(
            current.caption!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (current.credit != null) ...[
          const SizedBox(height: 2),
          Text(
            'Фото: ${current.credit}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  void _goTo(int target) {
    if (widget.images.length < 2) return;
    final next = (target + widget.images.length) % widget.images.length;
    _controller.animateToPage(
      next,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _openFullscreen(BuildContext context, int index) {
    showDialog<void>(
      context: context,
      builder: (_) => _FullscreenGallery(
        images: widget.images,
        initialIndex: index,
      ),
    );
  }
}

class _GalleryScrollBehavior extends MaterialScrollBehavior {
  const _GalleryScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };
}

class _GalleryArrow extends StatelessWidget {
  const _GalleryArrow({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        iconSize: 22,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black54,
          foregroundColor: Colors.white,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _FullscreenGallery extends StatefulWidget {
  const _FullscreenGallery({required this.images, required this.initialIndex});

  final List<SpotImage> images;
  final int initialIndex;

  @override
  State<_FullscreenGallery> createState() => _FullscreenGalleryState();
}

class _FullscreenGalleryState extends State<_FullscreenGallery> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int target) {
    if (widget.images.length < 2) return;
    final next = (target + widget.images.length) % widget.images.length;
    _controller.animateToPage(
      next,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final image = images[_index.clamp(0, images.length - 1)];
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: double.infinity,
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Stack(
          children: [
            Positioned.fill(
              child: ScrollConfiguration(
                behavior: const _GalleryScrollBehavior(),
                child: PageView.builder(
                  controller: _controller,
                  itemCount: images.length,
                  onPageChanged: (value) => setState(() => _index = value),
                  itemBuilder: (context, index) {
                    return InteractiveViewer(
                      maxScale: 4,
                      child: CachedNetworkImage(
                        imageUrl: images[index].url,
                        fit: BoxFit.contain,
                        placeholder: (_, _) =>
                            const Center(child: CircularProgressIndicator()),
                        errorWidget: (_, _, _) => const Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white54,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (images.length > 1) ...[
              Positioned(
                left: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _GalleryArrow(
                    icon: Icons.chevron_left,
                    tooltip: 'Предыдущее фото',
                    onTap: () => _goTo(_index - 1),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _GalleryArrow(
                    icon: Icons.chevron_right,
                    tooltip: 'Следующее фото',
                    onTap: () => _goTo(_index + 1),
                  ),
                ),
              ),
            ],
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                tooltip: 'Закрыть',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ),
            if (images.length > 1)
              Positioned(
                top: 14,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_index + 1} / ${images.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (image.credit != null)
              Positioned(
                left: 12,
                right: 56,
                bottom: 10,
                child: Text(
                  'Фото: ${image.credit}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.icon, required this.text, this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = onTap == null ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.primary;
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
          if (onTap != null)
            Icon(Icons.open_in_new, size: 14, color: color),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}
