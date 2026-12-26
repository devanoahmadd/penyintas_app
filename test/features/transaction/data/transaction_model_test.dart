import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

void main() {
  final tModel = TransactionModel(
    id: 'tx-1',
    amount: 850000,
    category: 'housing',
    type: TransactionType.expense,
    note: 'Bayar kos',
    date: DateTime(2026, 7, 1),
    isFixed: true,
    isSynced: false,
    createdAt: DateTime(2026, 7, 1),
    updatedAt: DateTime(2026, 7, 1),
    sourceBillId: 7,
  );

  TransactionModel model({
    int? goalId,
    String? goalCloudId,
    int? sourceBillId,
    String? sourceBillCloudId,
  }) => TransactionModel(
    id: 'tx-1',
    amount: 850000,
    category: 'housing',
    type: TransactionType.expense,
    date: DateTime(2026, 7, 1),
    isFixed: true,
    isSynced: false,
    createdAt: DateTime(2026, 7, 1),
    updatedAt: DateTime(2026, 7, 1),
    goalId: goalId,
    goalCloudId: goalCloudId,
    sourceBillId: sourceBillId,
    sourceBillCloudId: sourceBillCloudId,
  );
  TransactionModel dari(Map<String, dynamic> ganti) =>
      TransactionModel.fromFirestore({...model().toFirestore(), ...ganti});

  test('dokumen memuat identitas cloud, bukan nomor lokal', () {
    final d = model(
      goalId: 3,
      goalCloudId: 'g-uuid',
      sourceBillId: 7,
      sourceBillCloudId: 'b-uuid',
    ).toFirestore();
    expect([d['goalCloudId'], d['sourceBillCloudId']], ['g-uuid', 'b-uuid']);
    expect(d.keys, isNot(anyElement(isIn(['goalId', 'sourceBillId']))));
  });

  test('tanpa tautan → kedua field ada dan null', () {
    final d = model().toFirestore();
    expect(d, containsPair('goalCloudId', null));
    expect(d, containsPair('sourceBillCloudId', null));
  });

  test('fromFirestore membaca identitas cloud dan mengabaikan goalId', () {
    final m = dari({
      'goalId': 3,
      'goalCloudId': 'g-uuid',
      'sourceBillCloudId': 'b-uuid',
    });
    expect(
      [m.goalId, m.goalCloudId, m.sourceBillCloudId],
      [null, 'g-uuid', 'b-uuid'],
    );
  });

  for (final slug in ['kursus_bahasa', 'data', 'campus']) {
    test('fromFirestore: slug $slug disimpan apa adanya', () {
      expect(dari({'category': slug}).category, slug);
    });
  }

  test('fromFirestore: tanpa field category → other', () {
    final d = model().toFirestore()..remove('category');
    expect(TransactionModel.fromFirestore(d).category, 'other');
  });

  test('identitas cloud terbawa di semua konversi, copyWith, dan props', () {
    final m = model(goalCloudId: 'g', sourceBillCloudId: 'b');
    final e = m.toEntity();
    for (final x in [
      m.copyWith(isSynced: true),
      TransactionModel.fromEntity(e),
      TransactionModel.fromEntity(e.copyWith(isFixed: false)),
    ]) {
      expect([x.goalCloudId, x.sourceBillCloudId], ['g', 'b']);
    }
    final c = m.toDriftCompanion();
    expect(
      [c.goalCloudId, c.sourceBillCloudId],
      [const Value('g'), const Value('b')],
    );
    expect(e, isNot(model(goalCloudId: 'g').toEntity()));
    expect(e, isNot(model(sourceBillCloudId: 'b').toEntity()));
  });

  test('withLinks: null mengosongkan, sourceBillId tidak berubah', () {
    final m = model(
      goalId: 3,
      goalCloudId: 'g',
      sourceBillId: 7,
      sourceBillCloudId: 'b',
    ).withLinks(goalId: null, goalCloudId: null, sourceBillCloudId: null);
    expect(
      [m.goalId, m.goalCloudId, m.sourceBillId, m.sourceBillCloudId],
      [null, null, 7, null],
    );
  });

  test(
    'toFirestore TIDAK mengandung key sourceBillId (K1 — link lokal murni)',
    () {
      final map = tModel.toFirestore();
      expect(map.containsKey('sourceBillId'), isFalse);
    },
  );

  test('toDriftCompanion: sourceBillId terbawa ke companion', () {
    final c = tModel.toDriftCompanion();
    expect(c.sourceBillId, const Value(7));
  });

  test('fromDrift: sourceBillId terbaca dari row', () {
    final row = Transaction(
      txId: 'tx-2',
      amount: 50000,
      category: 'food',
      type: 'expense',
      note: null,
      date: DateTime(2026, 7, 2),
      isFixed: false,
      isSynced: false,
      syncedAt: null,
      createdAt: DateTime(2026, 7, 2),
      updatedAt: DateTime(2026, 7, 2),
      goalId: null,
      sourceBillId: 7,
    );
    final model = TransactionModel.fromDrift(row);
    expect(model.sourceBillId, 7);
  });

  test(
    'roundtrip jalur tulis: fromEntity -> toDriftCompanion -> insert DB -> fromDrift membawa sourceBillId',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final entity = TransactionEntity(
        id: 'tx-3',
        amount: 850000,
        category: 'housing',
        type: TransactionType.expense,
        date: DateTime(2026, 7, 1),
        isFixed: true,
        isSynced: false,
        createdAt: DateTime(2026, 7, 1),
        updatedAt: DateTime(2026, 7, 1),
        sourceBillId: 7,
      );

      final model = TransactionModel.fromEntity(entity);
      await db.into(db.transactions).insert(model.toDriftCompanion());

      final row = await (db.select(
        db.transactions,
      )..where((t) => t.txId.equals('tx-3'))).getSingle();
      final back = TransactionModel.fromDrift(row);

      expect(back.sourceBillId, 7);
    },
  );

  test('copyWith(isSynced: true) tidak men-drop sourceBillId', () {
    final updated = tModel.copyWith(isSynced: true);
    expect(updated.isSynced, isTrue);
    expect(updated.sourceBillId, 7);
  });
}
