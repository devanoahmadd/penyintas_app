import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';

class CategoryModel extends CategoryEntity {
  const CategoryModel({
    required super.id,
    required super.slug,
    super.labelKey,
    super.labelOverride,
    required super.isBuiltIn,
    required super.isLimitable,
    required super.type,
    required super.sortOrder,
    super.iconSlug,
  });

  factory CategoryModel.fromRow(Category row) => CategoryModel(
    id: row.id,
    slug: row.slug,
    labelKey: row.labelKey,
    labelOverride: row.labelOverride,
    isBuiltIn: row.isBuiltIn,
    isLimitable: row.isLimitable,
    type: row.type,
    sortOrder: row.sortOrder,
    iconSlug: row.iconSlug,
  );

  /// [slug] = ID dokumen; field `slug` di dalam isi tidak dipakai. Melempar
  /// bila isi pokoknya rusak, sedangkan field pelengkap memakai nilai bawaan.
  /// `updatedAt` tidak dibaca karena tabelnya tidak menyimpannya.
  factory CategoryModel.fromFirestore(String slug, Map<String, dynamic> data) {
    final label = data['label'];
    final type = data['type'];
    if (label is! String || label.trim().isEmpty) {
      throw const FormatException('label');
    }
    if (type != 'expense' && type != 'income') {
      throw const FormatException('type');
    }
    final sortOrder = data['sortOrder'];
    final isLimitable = data['isLimitable'];
    final iconSlug = data['iconSlug'];
    return CategoryModel(
      id: 0,
      slug: slug,
      labelOverride: label,
      isBuiltIn: false,
      isLimitable: isLimitable is bool ? isLimitable : true,
      type: type as String,
      sortOrder: sortOrder is int ? sortOrder : 100,
      iconSlug: iconSlug is String ? iconSlug : null,
    );
  }

  /// Isi dokumen `categories/{slug}`. Hanya untuk kategori custom.
  Map<String, dynamic> toFirestore({required DateTime now}) => {
    'slug': slug,
    'label': labelOverride,
    'iconSlug': iconSlug,
    'type': type,
    'isLimitable': isLimitable,
    'sortOrder': sortOrder,
    'updatedAt': now.millisecondsSinceEpoch,
  };
}
