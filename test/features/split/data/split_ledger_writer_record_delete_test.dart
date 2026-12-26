import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_local_datasource.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _GalatBocor implements Exception {
  @override
  String toString() => 'SqliteException: parameters: Budi';
}

const _aku = SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true);
const _akuTalangi = SplitParticipant(
  id: 'p1',
  name: '',
  isMe: true,
  sharing: false,
);
const _raka = SplitParticipant(
  id: 'p2',
  name: 'Raka',
  isMe: false,
  sharing: true,
);
const _sinta = SplitParticipant(
  id: 'p3',
  name: 'Sinta',
  isMe: false,
  sharing: true,
);

SplitDraft _rata(
  int total, {
  List<SplitParticipant> orang = const [_aku, _raka, _sinta],
}) => SplitDraft(
  mode: SplitMode.equal,
  participants: orang,
  payerId: 'p1',
  equalTotal: total,
);

SplitSaveRequest _req(
  SplitDraft d, {
  String id = 's1',
  String title = 'Warung',
  int dayKey = 20260924,
  String? displayName = 'Devano',
}) => SplitSaveRequest(
  id: id,
  title: title,
  dayKey: dayKey,
  draft: d,
  displayName: displayName,
);

void main() {
  late AppDatabase db;
  late _Auth auth;
  late _User userA;
  late FixedClock clock;
  late int flush;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = _Auth();
    userA = _User();
    when(() => userA.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(userA);
    clock = FixedClock(DateTime(2026, 9, 24, 19, 30));
    flush = 0;
  });
  tearDown(() => db.close());

  SplitLedgerWriter penulis({
    SplitLedgerDebugHooks? hooks,
    Future<void> Function()? requestFlush,
    void Function(Object, StackTrace)? recordError,
  }) => SplitLedgerWriter(
    db: db,
    session: SessionGuard(db: db, auth: auth),
    clock: clock,
    requestFlush: requestFlush ?? () async => flush++,
    debugHooks: hooks,
    recordError: recordError,
  );

  Future<List<SyncQueueData>> antrean() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  Future<Split?> splitRow(String id) =>
      (db.select(db.splits)..where((t) => t.id.equals(id))).getSingleOrNull();
  Future<Transaction?> txRow(String splitId) => (db.select(
    db.transactions,
  )..where((t) => t.txId.equals('split_$splitId'))).getSingleOrNull();
  Future<void> kosongkanAntrean() => db.delete(db.syncQueue).go();

  void beralihKeAkunLain() {
    final userB = _User();
    when(() => userB.uid).thenReturn('u2');
    when(() => auth.currentUser).thenReturn(userB);
  }

  Future<void> sisipTxManual({
    String splitId = 's1',
    int amount = 1,
    String category = 'transport',
    String type = 'expense',
  }) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          txId: 'split_$splitId',
          amount: amount,
          category: category,
          type: type,
          date: DateTime(2026, 9, 24),
          createdAt: DateTime(2026, 9, 24),
          updatedAt: DateTime(2026, 9, 24),
          sourceSplitId: Value(splitId),
        ),
      );

  Future<void> setPayloadState(String id, int state) =>
      (db.update(db.splits)..where((t) => t.id.equals(id))).write(
        SplitsCompanion(payloadState: Value(state)),
      );

  Future<SplitLedgerWriter> tercatat() async {
    final w = penulis();
    await w.commitSave(_req(_rata(90000)));
    await w.recordMyShare(splitId: 's1', category: 'food');
    await kosongkanAntrean();
    await pumpEventQueue();
    flush = 0;
    return w;
  }

  DeletedSplitSnapshot ambil(Either<Failure, DeletedSplitSnapshot> r) =>
      r.getOrElse(() => throw StateError('gagal'));

  group('recordMyShare (N4, S-A1)', () {
    test(
      'T11.1 · baris tertaut lengkap + antre create (set penuh) berisi sourceSplitId',
      () async {
        final w = penulis();
        await w.commitSave(
          _req(_rata(90000), title: 'Warung', dayKey: 20260920),
        );
        await kosongkanAntrean();
        await pumpEventQueue();
        flush =
            0; // flush milik commitSave tak boleh menutupi flush recordMyShare
        final r = await w.recordMyShare(splitId: 's1', category: 'food');
        await pumpEventQueue();
        expect(
          r,
          const Right<Failure, RecordShareOutcome>(RecordShareOutcome.recorded),
        );
        final tx = (await txRow('s1'))!;
        expect(tx.amount, 30000);
        expect(tx.category, 'food');
        expect(tx.type, 'expense');
        expect(tx.note, 'Warung');
        expect(tx.date, DateTime(2026, 9, 20, 19, 30));
        expect(tx.isFixed, isFalse);
        expect(tx.goalId, isNull);
        expect(tx.sourceBillId, isNull);
        expect(tx.sourceSplitId, 's1');
        expect(tx.isSynced, isFalse);
        expect(
          [tx.createdAt, tx.updatedAt],
          [DateTime(2026, 9, 24, 19, 30), DateTime(2026, 9, 24, 19, 30)],
        );
        final q = (await antrean()).single;
        expect(
          (q.operation, q.collectionPath),
          (SyncOperation.create, 'users/u1/transactions/split_s1'),
        );
        expect((jsonDecode(q.data) as Map)['sourceSplitId'], 's1');
        expect(flush, 1);
      },
    );

    test(
      'T11.2 · tap ganda → alreadyRecorded, tetap SATU baris (PK split_{id}), tanpa antrean/flush baru',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await w.recordMyShare(splitId: 's1', category: 'food');
        await pumpEventQueue();
        final antreanSebelum = await antrean();
        final flushSebelum = flush;
        final r = await w.recordMyShare(splitId: 's1', category: 'transport');
        await pumpEventQueue();
        expect(
          r,
          const Right<Failure, RecordShareOutcome>(
            RecordShareOutcome.alreadyRecorded,
          ),
        );
        expect((await txRow('s1'))!.category, 'food');
        expect(await antrean(), antreanSebelum);
        expect(flush, flushSebelum);
      },
    );

    test(
      'T11.3 · myShare 0 (Aku menalangi) → nothingToRecord, nol baris',
      () async {
        final w = penulis();
        await w.commitSave(
          _req(_rata(90000, orang: const [_akuTalangi, _raka, _sinta])),
        );
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Right<Failure, RecordShareOutcome>(
            RecordShareOutcome.nothingToRecord,
          ),
        );
        expect(await txRow('s1'), isNull);
      },
    );

    test('T11.4 · payloadState corrupt (2) → nothingToRecord', () async {
      final w = penulis();
      await w.commitSave(_req(_rata(90000)));
      await setPayloadState('s1', 2);
      expect(
        await w.recordMyShare(splitId: 's1', category: 'food'),
        const Right<Failure, RecordShareOutcome>(
          RecordShareOutcome.nothingToRecord,
        ),
      );
      expect(await txRow('s1'), isNull);
    });

    test(
      'T11.5 · invarian txId == "split_" + sourceSplitId untuk SETIAP baris bertautan',
      () async {
        final w = penulis();
        for (final id in ['a', 'b', 'c']) {
          await w.commitSave(_req(_rata(90000), id: id));
          await w.recordMyShare(splitId: id, category: 'food');
        }
        final rows = await (db.select(
          db.transactions,
        )..where((t) => t.sourceSplitId.isNotNull())).get();
        expect(rows, hasLength(3));
        for (final r in rows) {
          expect(r.txId, 'split_${r.sourceSplitId}');
        }
      },
    );

    test(
      'T11.6 · judul kosong → note null (judul default tak di-bake, L5)',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), title: ''));
        await w.recordMyShare(splitId: 's1', category: 'food');
        expect((await txRow('s1'))!.note, isNull);
      },
    );

    test(
      'T11.7 · predikat operasional A4 TETAP menghitung transaksi split (penjaga lintas fitur)',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), dayKey: 20260924));
        await w.recordMyShare(splitId: 's1', category: 'food');
        final a4 = ChallengeLocalDatasourceImpl(db);
        expect(
          await a4.spentInWeek(weekKey: 20260921, category: 'food'),
          30000,
        ); // Senin 21 Sep
      },
    );

    test('T11.8 · belum login → NotSignedInFailure', () async {
      final w = penulis();
      await w.commitSave(_req(_rata(90000)));
      when(() => auth.currentUser).thenReturn(null);
      expect(
        await w.recordMyShare(splitId: 's1', category: 'food'),
        const Left<Failure, RecordShareOutcome>(NotSignedInFailure()),
      );
    });

    // ── Penanda review: cabang penolakan defensif & irisan presedensi ──
    test(
      'T11.19 · baris split tidak ada → nothingToRecord, nol baris, nol antrean, tanpa flush',
      () async {
        final w = penulis();
        expect(
          await w.recordMyShare(splitId: 'tak-ada', category: 'food'),
          const Right<Failure, RecordShareOutcome>(
            RecordShareOutcome.nothingToRecord,
          ),
        );
        await pumpEventQueue();
        expect(await txRow('tak-ada'), isNull);
        expect(await antrean(), isEmpty);
        expect(flush, 0);
      },
    );

    test('T11.20 · payloadState newerVersion (1) → nothingToRecord', () async {
      final w = penulis();
      await w.commitSave(_req(_rata(90000)));
      await setPayloadState('s1', 1);
      expect(
        await w.recordMyShare(splitId: 's1', category: 'food'),
        const Right<Failure, RecordShareOutcome>(
          RecordShareOutcome.nothingToRecord,
        ),
      );
      expect(await txRow('s1'), isNull);
    });

    test(
      'T11.21 · irisan: myShare 0 DAN split_{id} sudah ada → nothingToRecord (bukan alreadyRecorded), baris lama utuh',
      () async {
        final w = penulis();
        await w.commitSave(
          _req(_rata(90000, orang: const [_akuTalangi, _raka, _sinta])),
        );
        await sisipTxManual();
        await kosongkanAntrean();
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Right<Failure, RecordShareOutcome>(
            RecordShareOutcome.nothingToRecord,
          ),
        );
        expect((await txRow('s1'))!.category, 'transport');
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T11.22 · irisan: payloadState ≠ ok DAN split_{id} sudah ada → nothingToRecord (bukan alreadyRecorded)',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await setPayloadState('s1', 2);
        await sisipTxManual();
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Right<Failure, RecordShareOutcome>(
            RecordShareOutcome.nothingToRecord,
          ),
        );
      },
    );

    test(
      'T11.23 · irisan: baris split tidak ada DAN split_{id} ada (dangling, E11) → nothingToRecord',
      () async {
        final w = penulis();
        await sisipTxManual(splitId: 'yatim');
        expect(
          await w.recordMyShare(splitId: 'yatim', category: 'food'),
          const Right<Failure, RecordShareOutcome>(
            RecordShareOutcome.nothingToRecord,
          ),
        );
      },
    );

    test(
      'T11.24 · K4: uid berganti di sela tangkap-token & transaksi → SessionChangedFailure, rollback (nol baris, nol antrean, tanpa flush)',
      () async {
        await penulis().commitSave(_req(_rata(90000)));
        await kosongkanAntrean();
        await pumpEventQueue();
        flush = 0;
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () async {
              beralihKeAkunLain();
            },
          ),
        );
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Left<Failure, RecordShareOutcome>(SessionChangedFailure()),
        );
        await pumpEventQueue();
        expect(await txRow('s1'), isNull);
        expect(await antrean(), isEmpty);
        expect(flush, 0);
      },
    );

    test(
      'T11.25 · K4: epoch naik (uid TETAP) di sela tangkap-token & transaksi → SessionChangedFailure, rollback',
      () async {
        await penulis().commitSave(_req(_rata(90000)));
        await kosongkanAntrean();
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () async {
              db.sessionEpoch++;
            },
          ),
        );
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Left<Failure, RecordShareOutcome>(SessionChangedFailure()),
        );
        expect(await txRow('s1'), isNull);
        expect(await antrean(), isEmpty);
      },
    );
  });

  group('delete & undo (S-D7, E17, E29)', () {
    test(
      'T11.9 · hapus split saja → transaksi tetap (jadi dangling, E11); antre delete split; flush sekali',
      () async {
        final w = await tercatat();
        final r = await w.delete(splitId: 's1', alsoDeleteTx: false);
        await pumpEventQueue();
        final snap = ambil(r);
        expect(await splitRow('s1'), isNull);
        expect(await txRow('s1'), isNotNull);
        expect(snap.transaction, isNull);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.delete, 'users/u1/splits/s1'),
        ]);
        expect(flush, 1);
      },
    );

    test(
      'T11.10 · hapus split + transaksi → keduanya hilang; antre delete berurutan split → tx',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        expect(await txRow('s1'), isNull);
        expect(snap.transaction!.sourceSplitId, 's1');
        expect(snap.token.uid, 'u1');
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.delete, 'users/u1/splits/s1'),
          (SyncOperation.delete, 'users/u1/transactions/split_s1'),
        ]);
      },
    );

    test(
      'T11.11 · deletedThisSession berisi id; dikosongkan otomatis saat epoch naik',
      () async {
        final w = await tercatat();
        await w.delete(splitId: 's1', alsoDeleteTx: false);
        expect(w.wasDeletedThisSession('s1'), isTrue);
        await db.clearAllLocalData();
        expect(w.wasDeletedThisSession('s1'), isFalse);
      },
    );

    test(
      'T11.12 · undo memulihkan split + transaksi (antre create, C1); keluar dari deletedThisSession; flush sekali',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        await kosongkanAntrean();
        await pumpEventQueue();
        flush = 0;
        final r = await w.undoDelete(snap);
        await pumpEventQueue();
        expect(r.isRight(), isTrue);
        expect(await splitRow('s1'), isNotNull);
        final tx = (await txRow('s1'))!;
        expect(tx.isSynced, isFalse);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
          (SyncOperation.create, 'users/u1/transactions/split_s1'),
        ]);
        expect(w.wasDeletedThisSession('s1'), isFalse);
        expect(flush, 1);
      },
    );

    test('urungkan hapus split mengembalikan identitas cloud '
        'transaksinya', () async {
      final w = await tercatat();
      await db
          .update(db.transactions)
          .write(
            const TransactionsCompanion(
              goalCloudId: Value('g-uuid'),
              sourceBillCloudId: Value('b-uuid'),
            ),
          );
      final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
      await w.undoDelete(snap);
      final t = (await txRow('s1'))!;
      expect([t.goalCloudId, t.sourceBillCloudId], ['g-uuid', 'b-uuid']);
      expect(
        jsonDecode((await antrean()).last.data),
        containsPair('goalCloudId', 'g-uuid'),
      );
    });

    test(
      'T11.13 · E29: undo setelah logout + login ulang uid SAMA → ditolak diam, nol baris',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        await db.clearAllLocalData(); // epoch naik; uid mock tetap 'u1'
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(SessionChangedFailure()),
        );
        expect(await splitRow('s1'), isNull);
      },
    );

    test(
      'T11.14 · E29: split_{id} sudah ada lagi (bentrok PK) → transaksi DILEWATI, split dipulihkan',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        await sisipTxManual();
        await kosongkanAntrean();
        expect((await w.undoDelete(snap)).isRight(), isTrue);
        expect(await splitRow('s1'), isNotNull);
        expect((await txRow('s1'))!.amount, 1); // tak ditimpa
        expect((await antrean()).map((e) => e.collectionPath), [
          'users/u1/splits/s1',
        ]);
      },
    );

    test(
      'T11.15 · hapus id yang tak ada → Left(CacheFailure), nol antrean, tanpa flush, tak masuk deletedThisSession',
      () async {
        final w = penulis();
        final r = await w.delete(splitId: 'tak-ada', alsoDeleteTx: true);
        await pumpEventQueue();
        expect(r, const Left<Failure, DeletedSplitSnapshot>(CacheFailure()));
        expect(await antrean(), isEmpty);
        expect(flush, 0);
        expect(w.wasDeletedThisSession('tak-ada'), isFalse);
      },
    );

    test(
      'T11.16 · V2: delete MASIH tertunda → dibatalkan (hilang dari antrean); create tetap diantrekan',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        // TANPA kosongkanAntrean: dua delete belum terkirim (mis. offline).
        expect((await antrean()).map((e) => e.operation), [
          SyncOperation.delete,
          SyncOperation.delete,
        ]);
        expect((await w.undoDelete(snap)).isRight(), isTrue);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
          (SyncOperation.create, 'users/u1/transactions/split_s1'),
        ]);
      },
    );

    test(
      'T11.17 · V2: putaran sync yang memegang salinan delete BASI tetap berakhir "ada" di cloud',
      () async {
        final fs = FakeFirebaseFirestore();
        final w = await tercatat();
        await fs.doc('users/u1/splits/s1').set({
          'id': 's1',
        }); // keadaan cloud sebelum hapus
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
        final basi = await antrean(); // salinan di memori putaran yang berjalan
        await w.undoDelete(snap); // membatalkan baris delete + mengantre create
        for (final item in basi) {
          await SyncDispatcher.dispatch(item, fs); // delete basi tetap terkirim
        }
        for (final item in await antrean()) {
          await SyncDispatcher.dispatch(item, fs);
        }
        expect((await fs.doc('users/u1/splits/s1').get()).exists, isTrue);
      },
    );

    test(
      'T11.18 · V2: snapshot split tak-bisa-dibuka → ValidationFailure, NOL tulisan & antrean tak tersentuh',
      () async {
        final w = await tercatat();
        await setPayloadState('s1', 1);
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
        final sebelum = await antrean();
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(ValidationFailure()),
        );
        expect(await splitRow('s1'), isNull);
        expect(await antrean(), sebelum);
      },
    );

    // ── Penanda review: delete ──
    test(
      'T11.26 · delete: belum login → NotSignedInFailure, split utuh',
      () async {
        final w = await tercatat();
        when(() => auth.currentUser).thenReturn(null);
        expect(
          await w.delete(splitId: 's1', alsoDeleteTx: true),
          const Left<Failure, DeletedSplitSnapshot>(NotSignedInFailure()),
        );
        expect(await splitRow('s1'), isNotNull);
        expect(await txRow('s1'), isNotNull);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T11.27 · K4: delete — uid berganti di sela → SessionChangedFailure, rollback total, id TIDAK masuk deletedThisSession',
      () async {
        await tercatat();
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () async {
              beralihKeAkunLain();
            },
          ),
        );
        expect(
          await w.delete(splitId: 's1', alsoDeleteTx: true),
          const Left<Failure, DeletedSplitSnapshot>(SessionChangedFailure()),
        );
        await pumpEventQueue();
        expect(await splitRow('s1'), isNotNull);
        expect(await txRow('s1'), isNotNull);
        expect(await antrean(), isEmpty);
        expect(w.wasDeletedThisSession('s1'), isFalse);
        expect(flush, 0);
      },
    );

    test(
      'T11.28 · K4: delete — epoch naik (uid TETAP) di sela → SessionChangedFailure, rollback total',
      () async {
        await tercatat();
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () async {
              db.sessionEpoch++;
            },
          ),
        );
        expect(
          await w.delete(splitId: 's1', alsoDeleteTx: true),
          const Left<Failure, DeletedSplitSnapshot>(SessionChangedFailure()),
        );
        expect(await splitRow('s1'), isNotNull);
        expect(await txRow('s1'), isNotNull);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T11.47 · delete: galat di dalam transaksi SESUDAH add ke himpunan (tx bertipe rusak) → Left(CacheFailure), rollback total, id TIDAK tertinggal di deletedThisSession',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await sisipTxManual(type: 'bogus', category: 'food');
        await kosongkanAntrean();
        await pumpEventQueue();
        flush = 0;
        final splitSebelum = await splitRow('s1');
        final txSebelum = await txRow('s1');
        // `TransactionModel.fromDrift` melempar (tipe 'bogus') saat snapshot
        // dibangun — SESUDAH `_himpunanTerhapus.add`, di dalam transaksi.
        expect(
          await w.delete(splitId: 's1', alsoDeleteTx: true),
          const Left<Failure, DeletedSplitSnapshot>(CacheFailure()),
        );
        await pumpEventQueue();
        expect(await splitRow('s1'), splitSebelum);
        expect(await txRow('s1'), txSebelum);
        expect(await antrean(), isEmpty);
        expect(w.wasDeletedThisSession('s1'), isFalse);
        expect(flush, 0);
      },
    );

    test(
      'T11.29 · alsoDeleteTx true tetapi transaksi belum dicatat → snapshot.transaction null, hanya satu delete antre',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await kosongkanAntrean();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        expect(snap.transaction, isNull);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.delete, 'users/u1/splits/s1'),
        ]);
      },
    );

    test(
      'T11.30 · snapshot memuat baris split APA ADANYA (payload sebagai teks) + token sesi',
      () async {
        final w = await tercatat();
        final sebelum = SplitModel.fromRow((await splitRow('s1'))!);
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
        expect(SplitModel.fromRowData(snap.split), sebelum);
        expect(sebelum.toRowData(), snap.split);
        expect(snap.token.uid, 'u1');
        expect(snap.token.epoch, db.sessionEpoch);
      },
    );

    // ── Penanda review: undoDelete ──
    test(
      'T11.31 · E29: undo oleh akun LAIN (uid beda, epoch sama) → SessionChangedFailure, nol baris',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        await kosongkanAntrean();
        beralihKeAkunLain();
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(SessionChangedFailure()),
        );
        expect(await splitRow('s1'), isNull);
        expect(await txRow('s1'), isNull);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T11.32 · irisan: sesi berubah DAN payloadState ≠ ok → SessionChangedFailure menang (bukan ValidationFailure)',
      () async {
        final w = await tercatat();
        await setPayloadState('s1', 2);
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
        await db.clearAllLocalData();
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(SessionChangedFailure()),
        );
      },
    );

    test(
      'T11.42 · irisan: akun LAIN (uid beda, epoch sama) DAN payloadState ≠ ok → SessionChangedFailure menang (pemeriksaan uid di depan)',
      () async {
        final w = await tercatat();
        await setPayloadState('s1', 2);
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
        beralihKeAkunLain();
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(SessionChangedFailure()),
        );
      },
    );

    test(
      'T11.33 · V2: snapshot split corrupt (2) → ValidationFailure, nol tulisan',
      () async {
        final w = await tercatat();
        await setPayloadState('s1', 2);
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
        final sebelum = await antrean();
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(ValidationFailure()),
        );
        expect(await splitRow('s1'), isNull);
        expect(await antrean(), sebelum);
      },
    );

    test(
      'T11.34 · K4: sesi berubah DI SELA pemeriksaan awal & transaksi → SessionChangedFailure, rollback total (pembatalan delete tertunda ikut batal)',
      () async {
        final w0 = await tercatat();
        final snap = ambil(await w0.delete(splitId: 's1', alsoDeleteTx: true));
        final sebelum = await antrean(); // dua delete tertunda
        expect(sebelum, hasLength(2));
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () async {
              db.sessionEpoch++;
            },
          ),
        );
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(SessionChangedFailure()),
        );
        expect(await splitRow('s1'), isNull);
        expect(await txRow('s1'), isNull);
        expect(await antrean(), sebelum);
      },
    );

    test(
      'T11.46 · K4: undo — uid berganti DI SELA pemeriksaan awal & transaksi (epoch TETAP) → SessionChangedFailure, rollback total (pembatalan delete tertunda ikut batal)',
      () async {
        final w0 = await tercatat();
        final snap = ambil(await w0.delete(splitId: 's1', alsoDeleteTx: true));
        final sebelum = await antrean(); // dua delete tertunda
        expect(sebelum, hasLength(2));
        await pumpEventQueue();
        flush = 0; // flush milik delete tak boleh dihitung sebagai flush undo
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () async {
              beralihKeAkunLain();
            },
          ),
        );
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(SessionChangedFailure()),
        );
        await pumpEventQueue();
        expect(await splitRow('s1'), isNull);
        expect(await txRow('s1'), isNull);
        expect(await antrean(), sebelum);
        expect(flush, 0);
      },
    );

    test(
      'T11.35 · tap ganda Urungkan → Right, tetap SATU split & SATU transaksi',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        expect((await w.undoDelete(snap)).isRight(), isTrue);
        expect((await w.undoDelete(snap)).isRight(), isTrue);
        expect(await db.select(db.splits).get(), hasLength(1));
        expect(await db.select(db.transactions).get(), hasLength(1));
      },
    );

    test(
      'T11.36 · undo memulihkan baris byte-per-byte; transaksi identik KECUALI isSynced → false',
      () async {
        final w = await tercatat();
        await (db.update(
          db.transactions,
        )..where((t) => t.txId.equals('split_s1'))).write(
          const TransactionsCompanion(
            isSynced: Value(true),
            category: Value('transport'),
            note: Value('Catatan hasil edit'),
          ),
        );
        final splitSebelum = (await splitRow('s1'))!;
        final txSebelum = (await txRow('s1'))!;
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        expect((await w.undoDelete(snap)).isRight(), isTrue);
        expect(await splitRow('s1'), splitSebelum);
        final tx = (await txRow('s1'))!;
        expect(tx.isSynced, isFalse);
        expect(tx.copyWith(isSynced: true), txSebelum);
      },
    );

    test(
      'T11.37 · V2: undo hanya membatalkan item DELETE ber-path-nya; delete path lain & create lama tetap',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), id: 's1'));
        await w.recordMyShare(splitId: 's1', category: 'food');
        await w.commitSave(_req(_rata(60000), id: 's2'));
        await w.delete(splitId: 's2', alsoDeleteTx: false);
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        expect((await w.undoDelete(snap)).isRight(), isTrue);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
          (SyncOperation.create, 'users/u1/transactions/split_s1'),
          (SyncOperation.create, 'users/u1/splits/s2'),
          (SyncOperation.delete, 'users/u1/splits/s2'),
          (SyncOperation.create, 'users/u1/splits/s1'),
          (SyncOperation.create, 'users/u1/transactions/split_s1'),
        ]);
      },
    );

    test(
      'T11.38 · antre create hasil undo = dokumen penuh dari baris yang dipulihkan (tanpa serverUpdatedAt, V5)',
      () async {
        final w = await tercatat();
        final sebelum = SplitModel.fromRow((await splitRow('s1'))!);
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
        await kosongkanAntrean();
        await w.undoDelete(snap);
        final q = (await antrean()).single;
        expect(jsonDecode(q.data), sebelum.toFirestore());
        expect(
          (jsonDecode(q.data) as Map).containsKey('serverUpdatedAt'),
          isFalse,
        );
      },
    );

    test(
      'T11.39 · requestFlush melempar SINKRON setelah commit → recordMyShare, delete, undoDelete tetap Right; data tertulis',
      () async {
        final w = penulis(requestFlush: () => throw Exception('putus sinkron'));
        await w.commitSave(_req(_rata(90000)));
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Right<Failure, RecordShareOutcome>(RecordShareOutcome.recorded),
        );
        expect(await txRow('s1'), isNotNull);
        final r = await w.delete(splitId: 's1', alsoDeleteTx: true);
        expect(r.isRight(), isTrue);
        expect(await splitRow('s1'), isNull);
        expect((await w.undoDelete(ambil(r))).isRight(), isTrue);
        await pumpEventQueue();
        expect(await splitRow('s1'), isNotNull);
        expect(await txRow('s1'), isNotNull);
      },
    );
  });

  // K4 (§6.4d) — `ensureCurrent` harus pernyataan TERAKHIR di dalam
  // transaksi. Hook `beforeTransaction` hanya bisa mengganti sesi SEBELUM
  // transaksi (guard di posisi mana pun lolos mengujinya), jadi sesi diganti
  // lewat `QueryInterceptor` Drift: epoch dinaikkan tepat SESUDAH insert
  // `sync_queue` terakhir milik unit kerja — sesudah semua tulisan, sebelum
  // commit. Guard yang digeser ke awal/tengah transaksi lolos, lalu commit
  // menyimpan tulisan milik sesi yang sudah berganti.
  group('K4 · sesi berganti tepat sebelum commit (QueryInterceptor Drift)', () {
    late _SesiBerubahSetelahAntre sisip;

    setUp(() async {
      await db.close();
      sisip = _SesiBerubahSetelahAntre();
      db = AppDatabase(NativeDatabase.memory().interceptWith(sisip));
    });

    test(
      'T11.43 · recordMyShare: sesi berganti sesudah tulisan terakhir, sebelum commit → SessionChangedFailure, rollback total',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await kosongkanAntrean();
        await pumpEventQueue();
        flush = 0;
        final splitSebelum = await splitRow('s1');
        sisip.pasang(sesudahInsertKe: 1, aksi: () => db.sessionEpoch++);
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Left<Failure, RecordShareOutcome>(SessionChangedFailure()),
        );
        await pumpEventQueue();
        expect(sisip.terpicu, isTrue);
        expect(await splitRow('s1'), splitSebelum);
        expect(await txRow('s1'), isNull);
        expect(await antrean(), isEmpty);
        expect(flush, 0);
      },
    );

    test(
      'T11.44 · delete: sesi berganti sesudah tulisan terakhir, sebelum commit → SessionChangedFailure, rollback total',
      () async {
        final w = await tercatat();
        final splitSebelum = await splitRow('s1');
        final txSebelum = await txRow('s1');
        // alsoDeleteTx: dua insert antrean (split, lalu tx) — pemicu di yang kedua.
        sisip.pasang(sesudahInsertKe: 2, aksi: () => db.sessionEpoch++);
        expect(
          await w.delete(splitId: 's1', alsoDeleteTx: true),
          const Left<Failure, DeletedSplitSnapshot>(SessionChangedFailure()),
        );
        await pumpEventQueue();
        expect(sisip.terpicu, isTrue);
        expect(await splitRow('s1'), splitSebelum);
        expect(await txRow('s1'), txSebelum);
        expect(await antrean(), isEmpty);
        expect(w.wasDeletedThisSession('s1'), isFalse);
        expect(flush, 0);
      },
    );

    test(
      'T11.45 · undoDelete: sesi berganti sesudah tulisan terakhir, sebelum commit → SessionChangedFailure, rollback total (delete tertunda tetap ada)',
      () async {
        final w = await tercatat();
        final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: true));
        final antreanSebelum = await antrean(); // dua delete tertunda
        expect(antreanSebelum, hasLength(2));
        await pumpEventQueue();
        flush = 0;
        // Dua insert antrean `create` (split, lalu tx) — pemicu di yang kedua.
        sisip.pasang(sesudahInsertKe: 2, aksi: () => db.sessionEpoch++);
        expect(
          await w.undoDelete(snap),
          const Left<Failure, Unit>(SessionChangedFailure()),
        );
        await pumpEventQueue();
        expect(sisip.terpicu, isTrue);
        expect(await splitRow('s1'), isNull);
        expect(await txRow('s1'), isNull);
        expect(await antrean(), antreanSebelum);
        expect(flush, 0);
      },
    );
  });

  group('SplitModel ↔ SplitRowData (snapshot Urungkan)', () {
    // Nilai SENGAJA berbeda satu sama lain (total ≠ myShare, createdAt ≠
    // updatedAt, id ≠ title, dst.) agar tukar-silang antar kolom terdeteksi.
    final model = SplitModel(
      id: 'x1',
      title: 'Judul unik',
      dayKey: 20260102,
      mode: SplitMode.itemized,
      total: 123456,
      myShare: 4321,
      paidByMe: false,
      payloadJson: '{"v":1,"unik":true}',
      payloadState: SplitPayloadState.corrupt,
      createdAt: DateTime(2026, 1, 2, 3, 4, 5),
      updatedAt: DateTime(2026, 6, 7, 8, 9, 10),
    );
    final data = SplitRowData(
      id: 'x1',
      title: 'Judul unik',
      dayKey: 20260102,
      mode: SplitMode.itemized,
      total: 123456,
      myShare: 4321,
      paidByMe: false,
      payloadJson: '{"v":1,"unik":true}',
      payloadState: SplitPayloadState.corrupt,
      createdAt: DateTime(2026, 1, 2, 3, 4, 5),
      updatedAt: DateTime(2026, 6, 7, 8, 9, 10),
    );

    test('T11.40 · toRowData menyalin SEMUA kolom persis', () {
      expect(model.toRowData(), data);
    });

    test('T11.41 · fromRowData menyalin SEMUA kolom persis', () {
      expect(SplitModel.fromRowData(data), model);
    });
  });

  group('Task 14A · try & saringan', () {
    void authRusak() =>
        when(() => auth.currentUser).thenThrow(StateError('auth rusak'));

    test(
      'T14A.31 · recordMyShare: currentUser melempar → CacheFailure',
      () async {
        final w = penulis();
        authRusak();
        expect(
          await w.recordMyShare(splitId: 's1', category: 'food'),
          const Left<Failure, RecordShareOutcome>(CacheFailure()),
        );
      },
    );

    test('T14A.32 · delete: currentUser melempar → CacheFailure', () async {
      final w = penulis();
      authRusak();
      expect(
        await w.delete(splitId: 's1', alsoDeleteTx: false),
        const Left<Failure, DeletedSplitSnapshot>(CacheFailure()),
      );
    });

    test('T14A.33 · undoDelete: currentUser melempar → CacheFailure', () async {
      final w = await tercatat();
      final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
      authRusak();
      expect(
        await w.undoDelete(snap),
        const Left<Failure, Unit>(CacheFailure()),
      );
    });

    late List<Object> dicatat;
    setUp(() => dicatat = []);

    SplitLedgerWriter penulisBocor() => penulis(
      recordError: (e, _) => dicatat.add(e),
      hooks: SplitLedgerDebugHooks(
        beforeTransaction: () async => throw _GalatBocor(),
      ),
    );

    void tanpaIsi() {
      expect(dicatat, hasLength(1));
      expect(dicatat.single.toString(), isNot(contains('Budi')));
      expect(dicatat.single.toString(), contains('galat tanpa isi'));
    }

    test('T14A.34 · recordMyShare: galat tersaring', () async {
      await penulisBocor().recordMyShare(splitId: 's1', category: 'food');
      tanpaIsi();
    });

    test('T14A.35 · delete: galat tersaring', () async {
      await penulisBocor().delete(splitId: 's1', alsoDeleteTx: false);
      tanpaIsi();
    });

    test('T14A.36 · undoDelete: galat tersaring', () async {
      final w = await tercatat();
      final snap = ambil(await w.delete(splitId: 's1', alsoDeleteTx: false));
      await penulisBocor().undoDelete(snap);
      tanpaIsi();
    });
  });
}

/// Menjalankan [aksi] tepat SESUDAH insert ke `sync_queue` ke-[sesudahInsertKe]
/// (1-based, dihitung sejak [pasang]) — yaitu sesudah tulisan terakhir sebuah
/// unit kerja writer dan sebelum commit. Insert itu SUDAH benar-benar
/// dijalankan di dalam transaksi; bila transaksi lalu di-rollback, baris
/// antreannya ikut hilang.
class _SesiBerubahSetelahAntre extends QueryInterceptor {
  int _sesudahInsertKe = 0;
  void Function()? _aksi;
  int _hitung = 0;

  /// True bila [aksi] sudah berjalan — mencegah test lolos diam-diam bila
  /// pemicunya tak pernah tercapai.
  bool terpicu = false;

  void pasang({required int sesudahInsertKe, required void Function() aksi}) {
    _sesudahInsertKe = sesudahInsertKe;
    _aksi = aksi;
    _hitung = 0;
    terpicu = false;
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final hasil = await executor.runInsert(statement, args);
    if (_aksi != null && statement.contains('sync_queue')) {
      _hitung++;
      if (_hitung == _sesudahInsertKe) {
        terpicu = true;
        _aksi!();
      }
    }
    return hasil;
  }
}
