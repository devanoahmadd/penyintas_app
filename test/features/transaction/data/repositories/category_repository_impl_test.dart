import 'dart:convert';
import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/category_model.dart';
import 'package:penyintas_app/features/transaction/data/repositories/category_repository_impl.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';

import '../../../../helpers/penulis.dart';

class _Remote extends Mock implements CategoryRemoteDatasource {}

class _Network extends Mock implements NetworkInfo {}

/// Datasource asli, dengan [sesudah] dijalankan setelah createCategory-nya.
class _Pembungkus extends CategoryLocalDatasourceImpl {
  _Pembungkus(super.db);
  void Function() sesudah = () {};

  @override
  Future<CategoryModel> createCategory(CategoryEntity category) async {
    final hasil = await super.createCategory(category);
    sesudah();
    return hasil;
  }
}

void main() {
  late AppDatabase db;
  late _Pembungkus local;
  late CategoryRepositoryImpl repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    local = _Pembungkus(db);
    final auth = authDengan('u1');
    repo = CategoryRepositoryImpl(
      local: local,
      remote: _Remote(),
      networkInfo: _Network(),
      outbox: penulis(db, auth),
      session: SessionGuard(db: db, auth: auth),
      guards: PullGuards(
        db: db,
        sent: SentPaths(sessionEpoch: () => db.sessionEpoch),
      ),
    );
  });
  tearDown(() => db.close());

  CategoryEntity kategori(
    String slug, {
    int id = 0,
    String label = 'Kursus',
    String? icon,
    int urutan = 100,
  }) => CategoryEntity(
    id: id,
    slug: slug,
    labelOverride: label,
    isBuiltIn: false,
    isLimitable: true,
    type: 'expense',
    sortOrder: urutan,
    iconSlug: icon,
  );

  /// Langsung ke tabel, tanpa antrean.
  Future<int> tanam(CategoryEntity c) => db
      .into(db.categories)
      .insert(
        CategoriesCompanion.insert(
          slug: c.slug,
          labelOverride: Value(c.labelOverride),
          isBuiltIn: const Value(false),
          type: Value(c.type),
          sortOrder: Value(c.sortOrder),
          iconSlug: Value(c.iconSlug),
        ),
      );

  Future<List<SyncQueueData>> antrean() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  Future<List<String>> jalurAntrean() async => [
    for (final q in await antrean()) q.collectionPath,
  ];
  Map<String, dynamic> isi(SyncQueueData q) =>
      jsonDecode(q.data) as Map<String, dynamic>;
  Future<Category?> baris(String slug) => (db.select(
    db.categories,
  )..where((c) => c.slug.equals(slug))).getSingleOrNull();

  test('buat → baris dan antrean create dengan isi lengkap', () async {
    await repo.createCategory(kategori('kursus', icon: 'school'));
    final q = (await antrean()).single;
    expect(
      [q.collectionPath, q.operation],
      ['users/u1/categories/kursus', SyncOperation.create],
    );
    expect(
      isi(q),
      allOf(
        containsPair('slug', 'kursus'),
        containsPair('label', 'Kursus'),
        containsPair('iconSlug', 'school'),
        containsPair('type', 'expense'),
        containsPair('isLimitable', true),
        containsPair('sortOrder', 100),
        containsPair('updatedAt', isA<int>()),
      ),
    );
    expect(await baris('kursus'), isNotNull);
  });

  test('ubah → antrean update berisi baris yang tersimpan', () async {
    final id = await tanam(kategori('kursus', urutan: 120));
    // `sortOrder` tidak ikut diubah form, jadi isi antrean harus dari baris.
    final hasil = await repo.updateCategory(
      kategori('kursus', id: id, label: 'Les', urutan: 5),
    );
    expect(hasil, const Right<Failure, void>(null));
    final q = (await antrean()).single;
    expect(
      [q.collectionPath, q.operation],
      ['users/u1/categories/kursus', SyncOperation.update],
    );
    expect(
      isi(q),
      allOf(
        containsPair('label', 'Les'),
        containsPair('iconSlug', null),
        containsPair('sortOrder', 120),
      ),
    );
  });

  test('hapus tanpa limit lokal → tetap mengantrekan hapus limit di '
      'cloud', () async {
    await tanam(kategori('kursus'));
    await repo.deleteCategory('kursus');
    expect(await jalurAntrean(), [
      'users/u1/categories/kursus',
      'users/u1/budget_limits/kursus',
    ]);
    expect((await antrean()).map((q) => q.operation).toSet(), {
      SyncOperation.delete,
    });
    expect(await baris('kursus'), isNull);
  });

  test('slug sudah ada → pesan lama, nol antrean', () async {
    await tanam(kategori('kursus', label: 'Lama'));
    expect(
      await repo.createCategory(kategori('kursus', label: 'Baru')),
      const Left<Failure, CategoryEntity>(
        CacheFailure('Kategori dengan nama serupa sudah ada.'),
      ),
    );
    expect(await antrean(), isEmpty);
  });

  test('ubah yang sudah dihapus → gagal, nol antrean', () async {
    expect(
      (await repo.updateCategory(kategori('kursus', id: 99))).isLeft(),
      isTrue,
    );
    expect(await antrean(), isEmpty);
  });

  test('ubah dari form basi, slug-nya sudah dibuat lagi → gagal, nol '
      'antrean', () async {
    final id = await tanam(kategori('kursus', label: 'Baru'));
    final hasil = await repo.updateCategory(
      kategori('kursus', id: id + 1, label: 'Basi'),
    );
    expect(hasil.isLeft(), isTrue);
    expect((await baris('kursus'))!.labelOverride, 'Baru');
    expect(await antrean(), isEmpty);
  });

  test(
    'sesi berganti di tengah → SessionChangedFailure, baris batal',
    () async {
      local.sesudah = () => db.sessionEpoch++;
      expect(
        await repo.createCategory(kategori('kursus')),
        const Left<Failure, CategoryEntity>(SessionChangedFailure()),
      );
      expect(await baris('kursus'), isNull);
      expect(await antrean(), isEmpty);
    },
  );

  // App sungguhan membuka DB di isolate latar, dan galat dari sana tiba dengan
  // tipe lain daripada `NativeDatabase.memory()`.
  test('slug sudah ada di DB isolate latar → pesan lama, bukan galat '
      'tercatat', () async {
    final dir = await Directory.systemTemp.createTemp('kategori');
    final latar = AppDatabase(
      NativeDatabase.createInBackground(File('${dir.path}/uji.sqlite')),
    );
    addTearDown(() async {
      await latar.close();
      await dir.delete(recursive: true);
    });
    final auth = authDengan('u1');
    final dicatat = <Object>[];
    final repoLatar = CategoryRepositoryImpl(
      local: CategoryLocalDatasourceImpl(latar),
      remote: _Remote(),
      networkInfo: _Network(),
      outbox: penulis(latar, auth, recordError: (e, _) => dicatat.add(e)),
      session: SessionGuard(db: latar, auth: auth),
      guards: PullGuards(
        db: latar,
        sent: SentPaths(sessionEpoch: () => latar.sessionEpoch),
      ),
    );
    expect(
      (await repoLatar.createCategory(kategori('kursus'))).isRight(),
      true,
    );
    expect(
      await repoLatar.createCategory(kategori('kursus', label: 'Baru')),
      const Left<Failure, CategoryEntity>(
        CacheFailure('Kategori dengan nama serupa sudah ada.'),
      ),
    );
    expect(dicatat, isEmpty);
  });
}
