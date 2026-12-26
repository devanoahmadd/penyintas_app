import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

TransactionModel _model({
  String id = 'split_s1',
  String? sourceSplitId = 's1',
}) => TransactionModel(
  id: id,
  amount: 34966,
  category: 'food',
  type: TransactionType.expense,
  note: 'Warung Bu Tini',
  date: DateTime(2026, 9, 24, 19, 30),
  isFixed: false,
  isSynced: false,
  createdAt: DateTime(2026, 9, 24, 19, 30),
  updatedAt: DateTime(2026, 9, 24, 19, 30),
  sourceSplitId: sourceSplitId,
);

void main() {
  test(
    'T7.1 · toFirestore TANPA sourceSplitId saat null — bentuk dokumen transaksi biasa terkunci',
    () {
      expect(
        _model(id: 'uuid-1', sourceSplitId: null).toFirestore().keys.toSet(),
        {
          'id',
          'amount',
          'category',
          'type',
          'note',
          'date',
          'isFixed',
          'isSynced',
          'createdAt',
          'updatedAt',
          'goalCloudId',
          'sourceBillCloudId',
        },
      );
    },
  );

  test('T7.2 · toFirestore MENYERTAKAN sourceSplitId bila non-null (§6.5)', () {
    expect(_model().toFirestore()['sourceSplitId'], 's1');
  });

  test(
    'T7.3 · fromFirestore membaca sourceSplitId; dokumen lama tanpa field → null',
    () {
      final m = TransactionModel.fromFirestore(_model().toFirestore());
      expect(m.sourceSplitId, 's1');
      expect(
        TransactionModel.fromFirestore(
          _model(id: 'u', sourceSplitId: null).toFirestore(),
        ).sourceSplitId,
        isNull,
      );
    },
  );

  test(
    'T7.4 · entity ↔ model ↔ companion membawa sourceSplitId; copyWith(isSynced) tak men-drop',
    () {
      final e = _model().toEntity();
      expect(e.sourceSplitId, 's1');
      expect(TransactionModel.fromEntity(e).sourceSplitId, 's1');
      expect(_model().toDriftCompanion().sourceSplitId, const Value('s1'));
      expect(_model().copyWith(isSynced: true).sourceSplitId, 's1');
    },
  );

  test(
    'T7.5 · updateTransaction lokal mempertahankan sourceSplitId (K3a)',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final ds = TransactionLocalDataSourceImpl(db);
      await ds.saveTransaction(_model());
      // Edit kategori dari halaman Transaksi = model PENUH dari entity sheet edit.
      final diedit = TransactionModel.fromEntity(_model().toEntity());
      await ds.updateTransaction(diedit);
      final row = await (db.select(
        db.transactions,
      )..where((t) => t.txId.equals('split_s1'))).getSingle();
      expect(row.sourceSplitId, 's1');
      expect(TransactionModel.fromDrift(row).sourceSplitId, 's1');
    },
  );

  // Tambahan di luar daftar plan (T7.10-T7.11): sabotase S13/S14 selamat dari
  // T7.1-T7.9, jadi `copyWith`/`props` entity belum terkunci.
  test(
    'T7.10 · entity.copyWith(isFixed) (gerbang M1) tidak men-drop sourceSplitId',
    () {
      final e = _model().toEntity().copyWith(isFixed: true);
      expect(e.isFixed, isTrue);
      expect(e.sourceSplitId, 's1');
    },
  );

  test(
    'T7.11 · sourceSplitId ikut props: entity yang hanya beda tautan tidak sama',
    () {
      expect(_model().toEntity(), _model().toEntity());
      expect(
        _model().toEntity(),
        isNot(_model(sourceSplitId: 's2').toEntity()),
      );
      expect(
        _model().toEntity(),
        isNot(_model(sourceSplitId: null).toEntity()),
      );
    },
  );
}
