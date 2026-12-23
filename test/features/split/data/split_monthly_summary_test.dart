import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';

void main() {
  late AppDatabase db;
  late SplitLocalDatasourceImpl ds;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    ds = SplitLocalDatasourceImpl(db);
  });
  tearDown(() => db.close());

  Future<void> split(
    String id,
    int dayKey, {
    required int total,
    required int my,
    required bool paidByMe,
    int state = 0,
  }) => db
      .into(db.splits)
      .insert(
        SplitsCompanion.insert(
          id: id,
          title: '',
          dayKey: dayKey,
          mode: 'equal',
          total: total,
          myShare: my,
          paidByMe: paidByMe,
          payload: '{}',
          payloadState: Value(state),
          createdAt: DateTime(2026, 9, 1),
          updatedAt: DateTime(2026, 9, 1),
        ),
      );

  Future<void> catat(String splitId, int amount) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          txId: 'split_$splitId',
          amount: amount,
          category: 'food',
          type: 'expense',
          date: DateTime(2026, 9, 24),
          createdAt: DateTime(2026, 9, 24),
          updatedAt: DateTime(2026, 9, 24),
          sourceSplitId: Value(splitId),
        ),
      );

  test(
    'T30.1 · agregat per bulan: count semua, talangan hanya paidByMe, belum dicatat mengecualikan tercatat/rusak/0',
    () async {
      await split(
        'a',
        20260924,
        total: 90000,
        my: 30000,
        paidByMe: true,
      ); // belum dicatat
      await split('b', 20260910, total: 50000, my: 25000, paidByMe: false);
      await catat('b', 25000); // tercatat
      await split(
        'c',
        20260905,
        total: 40000,
        my: 10000,
        paidByMe: true,
        state: 2,
      ); // rusak
      await split(
        'd',
        20261002,
        total: 20000,
        my: 0,
        paidByMe: true,
      ); // Aku menalangi penuh
      final r = await ds.watchMonthlySummaries().first;
      expect(r, [
        const SplitMonthlySummary(
          monthKey: 202610,
          count: 1,
          myShareSum: 0,
          coveredSum: 20000,
          unrecordedSum: 0,
        ),
        const SplitMonthlySummary(
          monthKey: 202609,
          count: 3,
          myShareSum: 65000,
          coveredSum: 90000,
          unrecordedSum: 30000,
        ),
      ]);
    },
  );

  test(
    'T30.2 · batas bulan dari dayKey murni: 20260930 & 20261001 di bulan berbeda',
    () async {
      await split('x', 20260930, total: 10000, my: 5000, paidByMe: false);
      await split('y', 20261001, total: 10000, my: 5000, paidByMe: false);
      final r = await ds.watchMonthlySummaries().first;
      expect(r.map((s) => (s.monthKey, s.count)), [(202610, 1), (202609, 1)]);
    },
  );

  test(
    'T30.3 · reaktif: mencatat split → "belum dicatat" turun (subquery ikut dipantau)',
    () async {
      await split('a', 20260924, total: 90000, my: 30000, paidByMe: true);
      final emisi = <int>[];
      final sub = ds.watchMonthlySummaries().listen(
        (l) => emisi.add(l.single.unrecordedSum),
      );
      await pumpEventQueue();
      await catat('a', 30000);
      await pumpEventQueue();
      await sub.cancel();
      expect(emisi, [30000, 0]);
    },
  );
}
