import '../../errors/model/category_errors.dart';

/// A transaction category (the `categories` table).
///
/// [slug] is stable: a rename keeps it. [colorToken] is a DESIGN.md
/// `cat-<name>` token and [iconKey] a key into the UI's icon set; an unknown
/// one renders as `transfers`. [archivedAt] is UTC epoch ms.
final class Category {
  /// Throws [EmptyCategoryNameError] when [name] is blank.
  Category({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.colorToken,
    required this.slug,
    this.archivedAt,
  }) {
    if (name.trim().isEmpty) throw const EmptyCategoryNameError();
  }

  final String id;
  final String name;
  final String iconKey;
  final String colorToken;
  final String slug;
  final int? archivedAt;

  bool get isArchived => archivedAt != null;

  /// A copy with the given fields replaced. Pass `clearArchivedAt: true` to
  /// unarchive.
  Category copyWith({
    String? name,
    String? iconKey,
    String? colorToken,
    int? archivedAt,
    bool clearArchivedAt = false,
  }) => Category(
    id: id,
    name: name ?? this.name,
    iconKey: iconKey ?? this.iconKey,
    colorToken: colorToken ?? this.colorToken,
    slug: slug,
    archivedAt: clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
  );

  @override
  bool operator ==(Object other) =>
      other is Category &&
      other.id == id &&
      other.name == name &&
      other.iconKey == iconKey &&
      other.colorToken == colorToken &&
      other.slug == slug &&
      other.archivedAt == archivedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, iconKey, colorToken, slug, archivedAt);

  @override
  String toString() =>
      'Category($slug, "$name"'
      '${isArchived ? ', archived $archivedAt' : ''})';
}
