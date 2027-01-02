/// One item of GET /users/me/favourites/templates.
class FavouriteTemplate {
  final int id;
  final String uid;
  final int? familyId;
  final String familyUid;
  final String name;
  final int? categoryId;
  final String thumbnailS3Key;
  final String templateType;
  final bool isPremium;
  final bool isLocked;
  final bool isFavourited;
  final FavouriteTemplateSize? size;

  const FavouriteTemplate({
    required this.id,
    required this.uid,
    required this.familyId,
    required this.familyUid,
    required this.name,
    required this.categoryId,
    required this.thumbnailS3Key,
    required this.templateType,
    required this.isPremium,
    required this.isLocked,
    required this.isFavourited,
    required this.size,
  });

  bool get isVideo => templateType.toLowerCase() == 'video';

  factory FavouriteTemplate.fromJson(Map<String, dynamic> json) {
    final size = json['TemplateSize'];
    return FavouriteTemplate(
      id: _int(json['id']) ?? 0,
      uid: '${json['uid'] ?? ''}',
      familyId: _int(json['family_id']),
      familyUid: '${json['family_uid'] ?? ''}',
      name: '${json['name'] ?? ''}',
      categoryId: _int(json['category_id']),
      thumbnailS3Key: '${json['thumbnail_s3_key'] ?? ''}',
      templateType: '${json['template_type'] ?? ''}',
      isPremium: _bool(json['is_premium']),
      isLocked: _bool(json['is_locked']),
      isFavourited: _bool(json['is_favourited']),
      size: size is Map
          ? FavouriteTemplateSize.fromJson(Map<String, dynamic>.from(size))
          : null,
    );
  }
}

class FavouriteTemplateSize {
  final String slug;
  final String name;
  final int width;
  final int height;

  const FavouriteTemplateSize({
    required this.slug,
    required this.name,
    required this.width,
    required this.height,
  });

  factory FavouriteTemplateSize.fromJson(Map<String, dynamic> json) =>
      FavouriteTemplateSize(
        slug: '${json['slug'] ?? ''}',
        name: '${json['name'] ?? ''}',
        width: _int(json['width']) ?? 0,
        height: _int(json['height']) ?? 0,
      );
}

int? _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

/// API sends 0 / 1 for some flags and true / false for others.
bool _bool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
