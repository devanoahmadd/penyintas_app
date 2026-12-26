import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/category_model.dart';
import 'package:penyintas_app/features/transaction/data/repositories/category_repository_impl.dart';

import '../../../../helpers/penulis.dart';
import '../../../../helpers/uji_tarikan.dart';

class _Kategori implements JenisTarikan {
  @override
  String get koleksi => 'categories';

  @override
  Future<Either<Failure, int>> Function() bangun(AlatTarikan a) =>
      CategoryRepositoryImpl(
        local: CategoryLocalDatasourceImpl(a.db),
        remote: CategoryRemoteDatasourceImpl(firestore: a.firestore),
        networkInfo: a.network,
        outbox: penulis(a.db, a.auth),
        session: a.session,
        guards: a.guards,
        recordError: a.catat,
      ).syncCategoriesFromRemote;

  @override
  Map<String, dynamic> dokumenInti(int nilai) => {
    'label': 'Nama $nilai',
    'type': 'expense',
  };

  @override
  Map<String, dynamic> dokumen(int nilai) => {
    ...dokumenInti(nilai),
    'iconSlug': 'school',
    'isLimitable': false,
    'sortOrder': 130,
    'updatedAt': 1,
  };

  @override
  Future<void> tanam(AppDatabase db, String slug, int nilai) => db
      .into(db.categories)
      .insert(
        CategoriesCompanion.insert(
          slug: slug,
          labelOverride: Value('Nama $nilai'),
          isBuiltIn: const Value(false),
        ),
      );

  @override
  Future<Map<String, int>> isi(AppDatabase db) async => {
    for (final c in await db.select(db.categories).get())
      if (!c.isBuiltIn) c.slug: int.parse(c.labelOverride!.split(' ').last),
  };

  @override
  Future<void> periksaNilaiBawaan(AppDatabase db, String slug) async {
    final c = (await db.select(db.categories).get()).singleWhere(
      (c) => c.slug == slug,
    );
    expect([c.sortOrder, c.isLimitable, c.iconSlug], [100, true, null]);
  }
}

void main() {
  final jenis = _Kategori();
  ujiTarikan(jenis);

  test('kategori bawaan di cloud tidak menimpa yang lokal', () async {
    final a = AlatTarikan(jenis)..server({'food': 9});
    addTearDown(a.db.close);
    expect(await a.tarik(), const Right<Failure, int>(0));
    final food = (await a.db.select(a.db.categories).get()).singleWhere(
      (c) => c.slug == 'food',
    );
    expect(
      [food.isBuiltIn, food.labelKey, food.labelOverride],
      [true, 'category_food', null],
    );
  });

  test('semua kolom terbawa; barisnya custom', () async {
    final a = AlatTarikan(jenis)..server({'hobi': 3});
    addTearDown(a.db.close);
    await a.tarik();
    final c = (await a.db.select(a.db.categories).get()).singleWhere(
      (c) => c.slug == 'hobi',
    );
    expect(
      [
        c.labelOverride,
        c.labelKey,
        c.isBuiltIn,
        c.isLimitable,
        c.type,
        c.sortOrder,
        c.iconSlug,
      ],
      ['Nama 3', null, false, false, 'expense', 130, 'school'],
    );
  });

  group('CategoryModel.fromFirestore', () {
    for (final (nama, ubah) in <(String, Map<String, dynamic>)>[
      ('label kosong', {'label': ''}),
      ('label angka', {'label': 7}),
      ('label null', {'label': null}),
      ('type tidak dikenal', {'type': 'x'}),
      ('type null', {'type': null}),
    ]) {
      test('$nama → melempar', () {
        expect(
          () =>
              CategoryModel.fromFirestore('x', {...jenis.dokumen(1), ...ubah}),
          throwsA(isA<FormatException>()),
        );
      });
    }

    test('pelengkap salah tipe → nilai bawaan', () {
      final c = CategoryModel.fromFirestore('x', {
        ...jenis.dokumen(1),
        'sortOrder': 'a',
        'isLimitable': 1,
        'iconSlug': 5,
      });
      expect([c.sortOrder, c.isLimitable, c.iconSlug], [100, true, null]);
    });
  });
}
