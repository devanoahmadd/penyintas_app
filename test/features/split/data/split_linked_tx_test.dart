import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';

void main() {
  test(
    'T22.10 · watchLinkedTransaction: null → baris split_{id} setelah dicatat',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final ds = SplitLocalDatasourceImpl(db);
      final emisi = <String?>[];
      final sub = ds
          .watchLinkedTransaction('s1')
          .listen((m) => emisi.add(m?.category));
      await pumpEventQueue();
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              txId: 'split_s1',
              amount: 30000,
              category: 'transport',
              type: 'expense',
              date: DateTime(2026, 9, 24),
              createdAt: DateTime(2026, 9, 24),
              updatedAt: DateTime(2026, 9, 24),
              sourceSplitId: const Value('s1'),
            ),
          );
      await pumpEventQueue();
      await sub.cancel();
      expect(emisi, [null, 'transport']);
    },
  );
}
