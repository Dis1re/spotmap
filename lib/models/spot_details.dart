/// Фото места из открытых источников (Wikimedia Commons).
class SpotImage {
  const SpotImage({
    required this.url,
    this.author,
    this.license,
    this.caption,
  });

  final String url;
  final String? author;
  final String? license;
  final String? caption;

  factory SpotImage.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key]?.toString().trim();
      return value == null || value.isEmpty ? null : value;
    }

    return SpotImage(
      url: json['url']?.toString() ?? '',
      author: text('author'),
      license: text('license'),
      caption: text('caption'),
    );
  }

  String? get credit {
    final parts = <String>[?author, ?license];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

/// Дополнительные сведения о месте: факты, история, ссылки, контакты и фото.
class SpotDetails {
  const SpotDetails({
    this.fact,
    this.history,
    this.wikipediaUrl,
    this.imageUrl,
    this.imageCredit,
    this.address,
    this.website,
    this.phone,
    this.openingHours,
    this.images = const [],
  });

  final String? fact;
  final String? history;
  final String? wikipediaUrl;

  /// Устаревшее одиночное фото (для обратной совместимости).
  final String? imageUrl;
  final String? imageCredit;
  final String? address;
  final String? website;
  final String? phone;
  final String? openingHours;
  final List<SpotImage> images;

  /// Все фотографии места, включая старое одиночное поле.
  List<SpotImage> get allImages {
    if (images.isNotEmpty) return images;
    if (imageUrl == null || imageUrl!.isEmpty) return const [];
    return [
      SpotImage(url: imageUrl!, author: imageCredit, caption: null),
    ];
  }

  factory SpotDetails.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key]?.toString().trim();
      return value == null || value.isEmpty ? null : value;
    }

    final parsedImages = <SpotImage>[];
    final rawImages = json['images'];
    if (rawImages is List) {
      for (final item in rawImages) {
        if (item is Map) {
          final image = SpotImage.fromJson(Map<String, dynamic>.from(item));
          if (image.url.isNotEmpty) parsedImages.add(image);
        } else if (item is String && item.trim().isNotEmpty) {
          parsedImages.add(SpotImage(url: item.trim()));
        }
      }
    }

    return SpotDetails(
      fact: text('fact'),
      history: text('history'),
      wikipediaUrl: text('wikipediaUrl'),
      imageUrl: text('imageUrl'),
      imageCredit: text('imageCredit'),
      address: text('address'),
      website: text('website'),
      phone: text('phone'),
      openingHours: text('openingHours'),
      images: parsedImages,
    );
  }
}
