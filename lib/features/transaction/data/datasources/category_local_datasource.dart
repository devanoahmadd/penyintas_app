import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/features/transaction/data/models/category_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';

abstract class CategoryLocalDatasource {
  Future<List<CategoryModel>> getCategories();
  Future<List<CategoryModel>> getLimitableCategories();
  // BARU Fase 3C:
  Future<CategoryModel> createCategory(CategoryEntity category);

  /// Jumlah baris yang berubah; 0 = kategorinya sudah tidak ada.
  Future<int> updateCategory(CategoryEntity category);

  /// `null` bila tidak ada.
  Future<CategoryModel?> findCategory(String slug);
  Future<void> deleteCategory(String slug); // cascade hapus budget_limits juga

  /// Sisipkan hasil tarikan yang belum ada di sini dan tidak dilewati [guard];
  /// kembalikan jumlahnya. Yang sudah ada tidak ditimpa. Baca, tulis, dan
  /// [ensureCurrent] (terakhir) berada di satu transaksi.
  Future<int> insertMissing(
    List<CategoryModel> models, {
    required PullGuard guard,
    required void Function() ensureCurrent,
  });
}

class CategoryLocalDatasourceImpl implements CategoryLocalDatasource {
  CategoryLocalDatasourceImpl(this._db);
  final AppDatabase _db;

  @override
  Future<List<CategoryModel>> getCategories() async {
    final rows = await (_db.select(
      _db.categories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).get();
    return rows.map(CategoryModel.fromRow).toList();
  }

  @override
  Future<List<CategoryModel>> getLimitableCategories() async {
    final rows =
        await (_db.select(_db.categories)
              ..where((c) => c.isLimitable)
              ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
            .get();
    return rows.map(CategoryModel.fromRow).toList();
  }

  @override
  Future<CategoryModel> createCategory(CategoryEntity category) =>
      _db.transaction(() async {
        // Diperiksa sendiri, bukan ditangkap dari galat UNIQUE: DB app berjalan
        // di isolate latar, dan galat dari sana bukan SqliteException.
        if (await findCategory(category.slug) != null) {
          throw const CacheException('Kategori dengan nama serupa sudah ada.');
        }
        final id = await _db
            .into(_db.categories)
            .insert(
              CategoriesCompanion(
                slug: Value(category.slug),
                labelOverride: Value(category.labelOverride),
                isBuiltIn: const Value(false),
                isLimitable: Value(category.isLimitable),
                type: Value(category.type),
                sortOrder: Value(category.sortOrder),
                iconSlug: Value(category.iconSlug),
              ),
            );
        return CategoryModel.fromRow(
          await (_db.select(
            _db.categories,
          )..where((c) => c.id.equals(id))).getSingle(),
        );
      });

  @override
  Future<int> updateCategory(CategoryEntity category) =>
      (_db.update(
        _db.categories,
      )..where((c) => c.id.equals(category.id))).write(
        CategoriesCompanion(
          labelOverride: Value(category.labelOverride),
          isLimitable: Value(category.isLimitable),
          iconSlug: Value(category.iconSlug),
        ),
      );

  @override
  Future<CategoryModel?> findCategory(String slug) async {
    final row = await (_db.select(
      _db.categories,
    )..where((c) => c.slug.equals(slug))).getSingleOrNull();
    return row == null ? null : CategoryModel.fromRow(row);
  }

  @override
  Future<void> deleteCategory(String slug) async {
    await _db.transaction(() async {
      // 1. Cascade: hapus budget_limits yang pakai slug ini
      await (_db.delete(
        _db.budgetLimits,
      )..where((b) => b.category.equals(slug))).go();
      // 2. Hapus kategori itu sendiri
      await (_db.delete(
        _db.categories,
      )..where((c) => c.slug.equals(slug))).go();
    });
  }

  @override
  Future<int> insertMissing(
    List<CategoryModel> models, {
    required PullGuard guard,
    required void Function() ensureCurrent,
  }) => _db.transaction(() async {
    final lewati = {
      ...await guard.skip(),
      for (final row in await _db.select(_db.categories).get()) row.slug,
    };
    final baru = [
      for (final m in models)
        if (!lewati.contains(m.slug)) m,
    ];
    for (final m in baru) {
      await _db
          .into(_db.categories)
          .insert(
            CategoriesCompanion.insert(
              slug: m.slug,
              labelOverride: Value(m.labelOverride),
              isBuiltIn: const Value(false),
              isLimitable: Value(m.isLimitable),
              type: Value(m.type),
              sortOrder: Value(m.sortOrder),
              iconSlug: Value(m.iconSlug),
            ),
          );
    }
    ensureCurrent();
    return baru.length;
  });
}
