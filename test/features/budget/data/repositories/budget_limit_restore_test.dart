import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_local_datasource.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/models/budget_limit_model.dart';
import 'package:penyintas_app/features/budget/data/repositories/budget_repository_impl.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_cycle.dart';

import '../../../../helpers/penulis.dart';
import '../../../../helpers/uji_tarikan.dart';

class _Limit implements JenisTarikan {
  @override
  String get koleksi => 'budget_limits';

  @override
  Future<Either<Failure, int>> Function() bangun(AlatTarikan a) =>
      BudgetRepositoryImpl(
        local: BudgetLocalDatasourceImpl(a.db),
        remote: BudgetRemoteDatasourceImpl(
          auth: a.auth,
          firestore: a.firestore,
        ),
        networkInfo: a.network,
        outbox: penulis(a.db, a.auth),
        session: a.session,
        guards: a.guards,
        recordError: a.catat,
      ).syncBudgetLimitsFromRemote;

  @override
  Map<String, dynamic> dokumenInti(int nilai) => {
    'limitAmount': nilai,
    'isEnabled': false,
  };

  @override
  Map<String, dynamic> dokumen(int nilai) => {
    ...dokumenInti(nilai),
    'cycleType': 'monthly',
    'updatedAt': 1700000000000,
  };

  @override
  Future<void> tanam(AppDatabase db, String slug, int nilai) => db
      .into(db.budgetLimits)
      .insert(
        BudgetLimitsCompanion.insert(
          category: slug,
          limitAmount: nilai,
          updatedAt: DateTime(2026),
        ),
      );

  @override
  Future<Map<String, int>> isi(AppDatabase db) async => {
    for (final l in await db.select(db.budgetLimits).get())
      l.category: l.limitAmount,
  };

  @override
  Future<void> periksaNilaiBawaan(AppDatabase db, String slug) async {
    final l = (await db.select(db.budgetLimits).get()).single;
    expect(
      [l.category, l.updatedAt, l.cycleType, l.isEnabled],
      [slug, DateTime.fromMillisecondsSinceEpoch(0), BudgetCycle.cycle, false],
    );
  }
}

void main() {
  final jenis = _Limit();
  ujiTarikan(jenis);

  test('semua kolom terbawa', () async {
    final a = AlatTarikan(jenis)..server({'hobi': 3});
    addTearDown(a.db.close);
    await a.tarik();
    final l = (await a.db.select(a.db.budgetLimits).get()).single;
    expect(
      [l.category, l.limitAmount, l.cycleType, l.isEnabled, l.updatedAt],
      [
        'hobi',
        3,
        BudgetCycle.monthly,
        false,
        DateTime.fromMillisecondsSinceEpoch(1700000000000),
      ],
    );
  });

  group('BudgetLimitModel.fromFirestore', () {
    for (final (nama, ubah) in <(String, Map<String, dynamic>)>[
      ('nominal teks', {'limitAmount': '1'}),
      ('nominal negatif', {'limitAmount': -1}),
      ('nominal NaN', {'limitAmount': double.nan}),
      ('nominal tak hingga', {'limitAmount': double.infinity}),
      ('nominal null', {'limitAmount': null}),
      ('isEnabled teks', {'isEnabled': 'ya'}),
      ('isEnabled null', {'isEnabled': null}),
    ]) {
      test('$nama → melempar', () {
        expect(
          () => BudgetLimitModel.fromFirestore('x', {
            ...jenis.dokumen(1),
            ...ubah,
          }),
          throwsA(isA<FormatException>()),
        );
      });
    }

    test('pelengkap salah tipe atau mustahil → nilai bawaan', () {
      for (final waktu in ['a', double.nan, 9000000000000000]) {
        final l = BudgetLimitModel.fromFirestore('x', {
          ...jenis.dokumen(1),
          'cycleType': 'mingguan',
          'updatedAt': waktu,
        });
        expect(
          [l.cycleType, l.updatedAt],
          [BudgetCycle.cycle, DateTime.fromMillisecondsSinceEpoch(0)],
        );
      }
    });

    test('nominal pecahan dari server tetap terbaca', () {
      final l = BudgetLimitModel.fromFirestore('x', {
        ...jenis.dokumen(1),
        'limitAmount': 50000.0,
      });
      expect(l.limitAmount, 50000);
    });
  });
}
