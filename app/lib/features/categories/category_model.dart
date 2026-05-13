/// Scope discriminator — a category belongs to ONE of these top-level types.
/// Stored as a plain string in Postgres so it round-trips cleanly.
enum CategoryScope { contact, catalog, gift }

extension CategoryScopeX on CategoryScope {
  String get db {
    return switch (this) {
      CategoryScope.contact => 'contact',
      CategoryScope.catalog => 'catalog',
      CategoryScope.gift => 'gift',
    };
  }

  String get label {
    return switch (this) {
      CategoryScope.contact => 'Contacts',
      CategoryScope.catalog => 'Catalogs',
      CategoryScope.gift => 'Gifts',
    };
  }

  static CategoryScope parse(String s) {
    return switch (s) {
      'contact' => CategoryScope.contact,
      'catalog' => CategoryScope.catalog,
      'gift' => CategoryScope.gift,
      _ => CategoryScope.contact,
    };
  }
}

class Category {
  Category({
    required this.id,
    required this.scope,
    required this.name,
    this.color,
    this.icon,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final CategoryScope scope;
  final String name;
  final String? color;
  final String? icon;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        scope: CategoryScopeX.parse(j['scope'] as String),
        name: j['name'] as String,
        color: j['color'] as String?,
        icon: j['icon'] as String?,
        notes: j['notes'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
      );
}
