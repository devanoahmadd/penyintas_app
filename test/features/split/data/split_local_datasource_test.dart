import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';

import '../split_test_fixtures.dart';

void main() {
  late AppDatabase db;
  late SplitLocalDatasourceImpl ds;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    ds = SplitLocalDatasourceImpl(db);
  });
  tearDown(() => db.close());

  Future<void> simpan(SplitModel m) =>
      db.into(db.splits).insert(m.toCompanion());
  Future<void> catat(
    String splitId, {
    String category = 'food',
    DateTime? createdAt,
  }) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          txId: 'split_$splitId',
          amount: 30000,
          category: category,
          type: 'expense',
          date: DateTime(2026, 9, 24, 12),
          createdAt: createdAt ?? DateTime(2026, 9, 24, 12),
          updatedAt: createdAt ?? DateTime(2026, 9, 24, 12),
          sourceSplitId: Value(splitId),
        ),
      );

  test('T9.7 · watchHeaders: urut dayKey turun lalu createdAt turun', () async {
    await simpan(splitRata(id: 'a', dayKey: 20260901));
    await simpan(
      splitRata(id: 'b', dayKey: 20260924, createdAt: DateTime(2026, 9, 24, 8)),
    );
    await simpan(
      splitRata(id: 'c', dayKey: 20260924, createdAt: DateTime(2026, 9, 24, 9)),
    );
    final h = await ds.watchHeaders().first;
    expect(h.map((e) => e.id), ['c', 'b', 'a']);
  });

  test(
    'T9.8 · isRecorded = EXISTS split_{id}; stream BEREAKSI saat transaksi dicatat',
    () async {
      await simpan(splitRata(id: 's1'));
      final emisi = <bool>[];
      final sub = ds.watchHeaders().listen(
        (h) => emisi.add(h.single.isRecorded),
      );
      await pumpEventQueue();
      await catat('s1');
      await pumpEventQueue();
      await sub.cancel();
      expect(emisi.first, isFalse);
      expect(emisi.last, isTrue);
    },
  );

  test('T9.9 · Riwayat TANPA decode payload (R1)', () async {
    await simpan(splitRata(id: 's1'));
    final awal = SplitPayloadCodec.debugDecodeCount;
    await ds.watchHeaders().first;
    expect(SplitPayloadCodec.debugDecodeCount, awal);
  });

  test(
    'T9.10 · watchById: null bila tak ada; (model, tercatat) bila ada',
    () async {
      expect(await ds.watchById('x').first, isNull);
      await simpan(splitRata(id: 's1'));
      await catat('s1');
      final (m, tercatat) = (await ds.watchById('s1').first)!;
      expect(m.id, 's1');
      expect(tercatat, isTrue);
    },
  );

  test(
    'T9.11 · recentByUpdatedAt(50): split ke-51 (tertua) tak ikut (S-C6)',
    () async {
      for (var i = 0; i < 51; i++) {
        await simpan(
          splitRata(
            id: 's$i',
            updatedAt: DateTime(2026, 1, 1).add(Duration(hours: i)),
          ),
        );
      }
      final r = await ds.recentByUpdatedAt(50);
      expect(r, hasLength(50));
      expect(r.first.id, 's50');
      expect(r.map((e) => e.id), isNot(contains('s0')));
    },
  );

  test(
    'T9.12 · latestMode: split ber-createdAt terbaru; kosong → null',
    () async {
      expect(await ds.latestMode(), isNull);
      await simpan(splitRata(id: 'a', createdAt: DateTime(2026, 9, 24, 9)));
      expect(await ds.latestMode(), SplitMode.equal);
    },
  );

  test('T9.13 · latestRecordedCategory: transaksi tertaut terbaru', () async {
    expect(await ds.latestRecordedCategory(), isNull);
    await catat('a', category: 'food', createdAt: DateTime(2026, 9, 20));
    await catat('b', category: 'transport', createdAt: DateTime(2026, 9, 24));
    expect(await ds.latestRecordedCategory(), 'transport');
  });

  test(
    'T9.14 · isExpenseCategory & firstExpenseCategory (seed built-in)',
    () async {
      expect(await ds.isExpenseCategory('food'), isTrue);
      expect(await ds.isExpenseCategory('income'), isFalse);
      expect(await ds.isExpenseCategory('tidak-ada'), isFalse);
      expect(await ds.firstExpenseCategory(), 'food'); // sortOrder 0
    },
  );

  test(
    'T9.15 · hasPendingSyncFor: cocok collectionPath PERSIS, bukan itemId',
    () async {
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              itemId: 's1',
              collectionPath: 'users/u1/goals/s1',
              data: '{}',
              operation: SyncOperation.delete,
              createdAt: DateTime.now(),
            ),
          );
      expect(await ds.hasPendingSyncFor('users/u1/splits/s1'), isFalse);
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              itemId: 's1',
              collectionPath: 'users/u1/splits/s1',
              data: '{}',
              operation: SyncOperation.delete,
              createdAt: DateTime.now(),
            ),
          );
      expect(await ds.hasPendingSyncFor('users/u1/splits/s1'), isTrue);
    },
  );

  test('T9.16 · insertIfAbsent: baris lokal TIDAK PERNAH ditimpa', () async {
    await simpan(splitRata(id: 's1', title: 'Lokal'));
    expect(
      await ds.insertIfAbsent(splitRata(id: 's1', title: 'Cloud')),
      isFalse,
    );
    expect(
      await ds.insertIfAbsent(splitRata(id: 's2', title: 'Cloud')),
      isTrue,
    );
    expect((await ds.findById('s1'))!.title, 'Lokal');
  });

  test(
    'T9.17 · rowsNeedingReevaluation hanya baris ≠ ok; setPayloadState',
    () async {
      await simpan(splitRata(id: 'ok'));
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'baru',
            ).toCompanion().copyWith(payloadState: const Value(1)),
          );
      final r = await ds.rowsNeedingReevaluation();
      expect(r.map((e) => e.id), ['baru']);
      await ds.setPayloadState('baru', SplitPayloadState.ok);
      expect(await ds.rowsNeedingReevaluation(), isEmpty);
    },
  );

  test('T9.18 · inTransaction: lempar di dalam → rollback', () async {
    await expectLater(
      ds.inTransaction(() async {
        await simpan(splitRata(id: 's1'));
        throw StateError('batal');
      }),
      throwsStateError,
    );
    expect(await ds.findById('s1'), isNull);
  });

  test(
    'T9.25 · V5 watermark: baca/tulis, timpa, dan tersapu clearAllLocalData',
    () async {
      expect(await ds.readRestoreMark(), isNull);
      await ds.writeRestoreMark(1790000000000);
      await ds.writeRestoreMark(1790000000500);
      expect(await ds.readRestoreMark(), 1790000000500);
      await db.clearAllLocalData();
      expect(await ds.readRestoreMark(), isNull);
    },
  );

  // ── Tambahan hasil sabotase: mutan yang lolos dari T9.7–T9.25 ──

  SplitModel itemized(String id, {required DateTime createdAt}) {
    final b = splitRata(id: id, createdAt: createdAt);
    return SplitModel(
      id: b.id,
      title: b.title,
      dayKey: b.dayKey,
      mode: SplitMode.itemized,
      total: b.total,
      myShare: b.myShare,
      paidByMe: b.paidByMe,
      payloadJson: b.payloadJson,
      payloadState: b.payloadState,
      createdAt: b.createdAt,
      updatedAt: b.updatedAt,
    );
  }

  test(
    'T9.S5 · latestMode: dua mode berbeda → yang createdAt TERBARU menang',
    () async {
      await simpan(itemized('lama', createdAt: DateTime(2026, 9, 20, 9)));
      await simpan(splitRata(id: 'baru', createdAt: DateTime(2026, 9, 24, 9)));
      expect(await ds.latestMode(), SplitMode.equal);
      await simpan(itemized('terbaru', createdAt: DateTime(2026, 9, 25, 9)));
      expect(await ds.latestMode(), SplitMode.itemized);
    },
  );

  test(
    'T9.S6 · latestRecordedCategory: transaksi biasa (tanpa sourceSplitId) diabaikan',
    () async {
      await catat('a', category: 'food', createdAt: DateTime(2026, 9, 20));
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              txId: 'uuid-biasa',
              amount: 5000,
              category: 'transport',
              type: 'expense',
              date: DateTime(2026, 9, 24),
              createdAt: DateTime(2026, 9, 24),
              updatedAt: DateTime(2026, 9, 24),
            ),
          );
      expect(await ds.latestRecordedCategory(), 'food');
    },
  );

  test(
    'T9.S7 · setPayloadState menulis kode yang diminta (bukan konstanta)',
    () async {
      await simpan(splitRata(id: 's1'));
      await ds.setPayloadState('s1', SplitPayloadState.corrupt);
      expect(
        (await ds.findById('s1'))!.payloadState,
        SplitPayloadState.corrupt,
      );
      await ds.setPayloadState('s1', SplitPayloadState.newerVersion);
      expect(
        (await ds.findById('s1'))!.payloadState,
        SplitPayloadState.newerVersion,
      );
    },
  );

  test(
    'T9.S8 · toCompanion → baris → fromRow identik (total ≠ myShare, createdAt ≠ updatedAt)',
    () async {
      final m = splitRata(
        id: 's1',
        createdAt: DateTime(2026, 9, 24, 12),
        updatedAt: DateTime(2026, 9, 25, 8),
      );
      await simpan(m);
      expect(await ds.findById('s1'), m);
    },
  );

  test(
    'T9.S9 · watchById memilih baris menurut id di antara beberapa baris',
    () async {
      await simpan(splitRata(id: 's1', title: 'Satu'));
      await simpan(splitRata(id: 's2', title: 'Dua'));
      final (m, _) = (await ds.watchById('s2').first)!;
      expect(m.title, 'Dua');
    },
  );
}
