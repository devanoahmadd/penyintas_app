import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/session/data_owner_guard.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _GalatBocor implements Exception {
  @override
  String toString() => 'SqliteException: parameters: Budi';
}

class _JamBocor implements AppClock {
  @override
  DateTime now() => throw _GalatBocor();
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
const _keluarga =
    '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}'; // 25 byte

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
  bool hapusCatatan = false,
}) => SplitSaveRequest(
  id: id,
  title: title,
  dayKey: dayKey,
  draft: d,
  displayName: displayName,
  deleteRecordIfZero: hapusCatatan,
);

/// Semantik `set(merge: true)` Firestore: map bersarang digabung kunci demi
/// kunci, list diganti utuh.
Map<String, dynamic> _gabungMerge(
  Map<String, dynamic> lama,
  Map<String, dynamic> baru,
) {
  final hasil = Map<String, dynamic>.of(lama);
  baru.forEach((k, v) {
    final l = hasil[k];
    hasil[k] = (l is Map<String, dynamic> && v is Map<String, dynamic>)
        ? _gabungMerge(l, v)
        : v;
  });
  return hasil;
}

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
    AppClock? jam,
  }) => SplitLedgerWriter(
    db: db,
    session: SessionGuard(db: db, auth: auth),
    clock: jam ?? clock,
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
  Future<void> catatManual({
    int amount = 30000,
    String? note = 'Warung',
    String category = 'food',
    DateTime? date,
    bool isSynced = false,
  }) {
    final d = date ?? DateTime(2026, 9, 24, 12, 15);
    return db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            txId: 'split_s1',
            amount: amount,
            category: category,
            type: 'expense',
            note: Value(note),
            date: d,
            isSynced: Value(isSynced),
            createdAt: d,
            updatedAt: d,
            sourceSplitId: const Value('s1'),
          ),
        );
  }

  Map<String, dynamic> payloadDari(Split row) =>
      jsonDecode(row.payload) as Map<String, dynamic>;

  // T10.1–T10.6 ada di session_guard_test.dart & split_tx_date_test.dart.
  group('commit split baru', () {
    test(
      'T10.7 · satu baris + satu item antrean create (path penuh) + requestFlush SETELAH commit',
      () async {
        var barisTerlihatSaatFlush = false;
        final w = penulis(
          requestFlush: () async {
            barisTerlihatSaatFlush = await splitRow('s1') != null;
            flush++;
          },
        );
        final r = await w.commitSave(_req(_rata(90000)));
        await pumpEventQueue();
        expect(r, const Right<Failure, SplitSaveOutcome>(SplitSaveOk()));
        final row = (await splitRow('s1'))!;
        expect(
          [row.total, row.myShare, row.paidByMe, row.mode, row.payloadState],
          [90000, 30000, true, 'equal', 0],
        );
        final q = await antrean();
        expect(q, hasLength(1));
        expect(q.single.operation, SyncOperation.create);
        expect(q.single.collectionPath, 'users/u1/splits/s1');
        expect(
          jsonDecode(q.single.data),
          SplitModel.fromRow(row).toFirestore(),
        );
        expect(flush, 1);
        expect(barisTerlihatSaatFlush, isTrue);
      },
    );

    test(
      'T10.8 · commit dua kali dengan id sama (S-D1) → satu baris; createdAt dipertahankan',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        clock.at = DateTime(2026, 9, 24, 20);
        await w.commitSave(_req(_rata(60000)));
        final rows = await db.select(db.splits).get();
        expect(rows, hasLength(1));
        expect(rows.single.createdAt, DateTime(2026, 9, 24, 19, 30));
        expect(rows.single.updatedAt, DateTime(2026, 9, 24, 20));
        expect(rows.single.total, 60000);
      },
    );
  });

  group('C1 & K3 — edit', () {
    test(
      'T10.9 · C1: edit menghapus peserta → item create berisi SELURUH baris; merge akan meninggalkan kunci basi',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await w.commitSave(_req(_rata(90000, orang: const [_aku, _raka])));
        final q = await antrean();
        expect(q.map((e) => e.operation), [
          SyncOperation.create,
          SyncOperation.create,
        ]);
        final baru = jsonDecode(q.last.data) as Map<String, dynamic>;
        expect(((baru['payload'] as Map)['result'] as Map)['shares'], {
          'p1': 45000,
          'p2': 45000,
        });
        // Bukti alasan C1: semantik merge menyisakan shares.p3 → dokumen "rusak".
        final digabung = _gabungMerge(
          jsonDecode(q.first.data) as Map<String, dynamic>,
          baru,
        );
        expect(
          SplitModel.fromFirestore('s1', digabung)!.payloadState,
          SplitPayloadState.corrupt,
        );
        expect(
          SplitModel.fromFirestore('s1', baru)!.payloadState,
          SplitPayloadState.ok,
        );
      },
    );

    test(
      'T10.10 · K3b: split tercatat diedit → update PARSIAL; kategori, catatan, createdAt bertahan',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await catatManual(
          note: 'Makan bareng kantor',
          category: 'transport',
          isSynced: true,
        );
        await kosongkanAntrean();
        await w.commitSave(_req(_rata(120000), dayKey: 20260920));
        final tx = (await txRow('s1'))!;
        expect(tx.amount, 40000);
        expect(
          tx.date,
          DateTime(2026, 9, 20, 12, 15),
        ); // hari pindah, jam lama dipertahankan (P4)
        expect(tx.category, 'transport');
        expect(tx.note, 'Makan bareng kantor');
        expect(
          tx.createdAt,
          DateTime(2026, 9, 24, 12, 15),
        ); // S-D8: anti-curang streak tetap
        expect(tx.isSynced, isFalse); // P1
        expect(tx.sourceSplitId, 's1');
        final q = await antrean();
        expect(q.map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
          (SyncOperation.update, 'users/u1/transactions/split_s1'),
        ]);
        expect(
          jsonDecode(q.last.data),
          TransactionModel.fromDrift(tx).toFirestore(),
        );
      },
    );

    test(
      'T10.11 · L5: catatan == judul lama → ikut judul baru; judul baru kosong → null',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), title: 'Warung'));
        await catatManual(note: 'Warung');
        await w.commitSave(_req(_rata(90000), title: 'Warung Bu Tini'));
        expect((await txRow('s1'))!.note, 'Warung Bu Tini');
        await w.commitSave(_req(_rata(90000), title: ''));
        expect((await txRow('s1'))!.note, isNull);
      },
    );

    test(
      'T10.12 · L5: catatan sudah diubah pengguna (E9) → TAK PERNAH disentuh',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), title: 'Warung'));
        await catatManual(note: 'Traktiran ultah');
        await w.commitSave(_req(_rata(90000), title: 'Warung Bu Tini'));
        expect((await txRow('s1'))!.note, 'Traktiran ultah');
      },
    );
  });

  group('E8 dua tahap', () {
    test(
      'T10.13 · tercatat + bagianku jadi 0 + tanpa izin → NeedsConfirm, NOL tulisan',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await catatManual();
        await kosongkanAntrean();
        final r = await w.commitSave(
          _req(_rata(90000, orang: const [_akuTalangi, _raka, _sinta])),
        );
        expect(
          r,
          const Right<Failure, SplitSaveOutcome>(SplitSaveNeedsConfirm(30000)),
        );
        expect((await splitRow('s1'))!.myShare, 30000);
        expect(await txRow('s1'), isNotNull);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T10.14 · dengan deleteRecordIfZero → transaksi dihapus + antre delete',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await catatManual();
        await kosongkanAntrean();
        final r = await w.commitSave(
          _req(
            _rata(90000, orang: const [_akuTalangi, _raka, _sinta]),
            hapusCatatan: true,
          ),
        );
        expect(r, const Right<Failure, SplitSaveOutcome>(SplitSaveOk()));
        expect(await txRow('s1'), isNull);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
          (SyncOperation.delete, 'users/u1/transactions/split_s1'),
        ]);
      },
    );

    test(
      'T10.15 · previewSave TIDAK menulis apa pun; Invalid / NeedsConfirm / Ok',
      () async {
        final w = penulis();
        expect(
          await w.previewSave(_req(_rata(90000), id: 'baru')),
          const Right<Failure, SplitSaveOutcome>(SplitSaveOk()),
        );
        expect(
          await w.previewSave(_req(_rata(0), id: 'baru')),
          const Right<Failure, SplitSaveOutcome>(
            SplitSaveInvalid([SplitInvalidReason.totalNotPositive]),
          ),
        );
        await w.commitSave(_req(_rata(90000)));
        await catatManual();
        await kosongkanAntrean();
        expect(
          await w.previewSave(
            _req(_rata(90000, orang: const [_akuTalangi, _raka, _sinta])),
          ),
          const Right<Failure, SplitSaveOutcome>(SplitSaveNeedsConfirm(30000)),
        );
        expect(await splitRow('baru'), isNull);
        expect(await antrean(), isEmpty);
        expect((await splitRow('s1'))!.myShare, 30000);
      },
    );
  });

  group('sesi (K4, C9) & atomisitas (S-A4)', () {
    test('T10.16 · belum login → NotSignedInFailure, nol baris (C9)', () async {
      when(() => auth.currentUser).thenReturn(null);
      final r = await penulis().commitSave(_req(_rata(90000)));
      expect(r, const Left<Failure, SplitSaveOutcome>(NotSignedInFailure()));
      expect(await db.select(db.splits).get(), isEmpty);
      expect(await antrean(), isEmpty);
    });

    test(
      'T10.17 · galat setelah upsert split → tak ada split, transaksi, maupun antrean yang tersisa',
      () async {
        final w0 = penulis();
        await w0.commitSave(_req(_rata(90000)));
        await catatManual();
        await kosongkanAntrean();
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            afterSplitWrite: () async => throw StateError('mati'),
          ),
        );
        final r = await w.commitSave(_req(_rata(120000)));
        expect(r.isLeft(), isTrue);
        expect((await splitRow('s1'))!.total, 90000);
        expect((await txRow('s1'))!.amount, 30000);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T10.18 · K4: sapuan di sela tangkap-token & transaksi, uid TETAP → rollback total',
      () async {
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () => db.clearAllLocalData(),
          ),
        );
        final r = await w.commitSave(_req(_rata(90000)));
        expect(
          r,
          const Left<Failure, SplitSaveOutcome>(SessionChangedFailure()),
        );
        expect(await db.select(db.splits).get(), isEmpty);
        expect(await antrean(), isEmpty);
      },
    );

    test('T10.19 · uid berganti sebelum commit → rollback', () async {
      final userB = _User();
      when(() => userB.uid).thenReturn('u2');
      final w = penulis(
        hooks: SplitLedgerDebugHooks(
          beforeTransaction: () async {
            when(() => auth.currentUser).thenReturn(userB);
          },
        ),
      );
      final r = await w.commitSave(_req(_rata(90000)));
      expect(r, const Left<Failure, SplitSaveOutcome>(SessionChangedFailure()));
      expect(await db.select(db.splits).get(), isEmpty);
    });

    test(
      'T10.20 · requestFlush yang melempar TIDAK menggagalkan commit (fire-and-forget)',
      () async {
        final w = penulis(requestFlush: () async => throw Exception('putus'));
        final r = await w.commitSave(_req(_rata(90000)));
        await pumpEventQueue();
        expect(r.isRight(), isTrue);
        expect(await splitRow('s1'), isNotNull);
      },
    );
  });

  group('meName, teks, P13', () {
    test(
      'T10.21 · meName dinormalisasi writer (P3): baris baru → spasi, > 80 grapheme dipotong',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), displayName: 'Dev\nano'));
        expect(
          ((payloadDari((await splitRow('s1'))!))['result'] as Map)['meName'],
          'Dev ano',
        );
        await w.commitSave(
          _req(_rata(90000), id: 's2', displayName: 'a' * 100),
        );
        expect(
          (((payloadDari((await splitRow('s2'))!))['result'] as Map)['meName']
                  as String)
              .length,
          80,
        );
      },
    );

    test(
      'T10.22 · edit menulis ulang meName dari displayName TERBARU (L6)',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), displayName: 'Devano'));
        await w.commitSave(_req(_rata(90000), displayName: 'Devano Ahmad'));
        expect(
          ((payloadDari((await splitRow('s1'))!))['result'] as Map)['meName'],
          'Devano Ahmad',
        );
      },
    );

    test(
      'T10.23 · Review Focus #4: displayName null → meName null, simpan sukses',
      () async {
        final r = await penulis().commitSave(
          _req(_rata(90000), displayName: null),
        );
        expect(r.isRight(), isTrue);
        expect(
          ((payloadDari((await splitRow('s1'))!))['result'] as Map)['meName'],
          isNull,
        );
      },
    );

    test(
      'T10.24 · judul 241 byte ditolak KLIEN (C2) → ValidationFailure, nol baris',
      () async {
        final judul = _keluarga * 9 + 'a' * 16; // 241 byte, 25 grapheme
        final r = await penulis().commitSave(_req(_rata(90000), title: judul));
        expect(r, const Left<Failure, SplitSaveOutcome>(ValidationFailure()));
        expect(await db.select(db.splits).get(), isEmpty);
      },
    );

    test(
      'T10.25 · P13: override aktif + taxBp 5000 → tersimpan taxBp 0, payload lolos codec',
      () async {
        const d = SplitDraft(
          mode: SplitMode.itemized,
          participants: [_aku, _raka],
          payerId: 'p1',
          items: [
            SplitItem(id: 'i1', name: 'nasi', amount: 30000, assignees: ['p1']),
            SplitItem(id: 'i2', name: 'mie', amount: 20000, assignees: ['p2']),
          ],
          taxBp: 5000,
          totalOverride: 60000,
        );
        await penulis().commitSave(_req(d));
        final row = (await splitRow('s1'))!;
        expect(payloadDari(row)['taxBp'], 0);
        expect(SplitModel.fromRow(row).decodePayload(), isA<SplitDecodeOk>());
      },
    );

    test(
      'T10.27 · V20: dayKey bukan tanggal kalender → ValidationFailure, nol baris',
      () async {
        final r = await penulis().commitSave(
          _req(_rata(90000), dayKey: 20260231),
        );
        expect(r, const Left<Failure, SplitSaveOutcome>(ValidationFailure()));
        expect(await db.select(db.splits).get(), isEmpty);
        expect(
          await penulis().previewSave(_req(_rata(90000), dayKey: 20260231)),
          const Left<Failure, SplitSaveOutcome>(ValidationFailure()),
        );
      },
    );

    test(
      'T10.28 · V20: dipindah ke DEPAN hari ini ditolak; dayKey lama yang memang di depan boleh dipertahankan',
      () async {
        // Hari ini (FixedClock) = 24 Sep 2026.
        expect(
          await penulis().commitSave(_req(_rata(90000), dayKey: 20260925)),
          const Left<Failure, SplitSaveOutcome>(ValidationFailure()),
        );
        // Split restore dari zona lebih timur: barisnya SUDAH ber-dayKey 25 Sep.
        await db
            .into(db.splits)
            .insert(
              SplitsCompanion.insert(
                id: 's1',
                title: 'Warung',
                dayKey: 20260925,
                mode: 'equal',
                total: 90000,
                myShare: 30000,
                paidByMe: true,
                payload: '{}',
                createdAt: DateTime(2026, 9, 24),
                updatedAt: DateTime(2026, 9, 24),
              ),
            );
        expect(
          await penulis().commitSave(_req(_rata(60000), dayKey: 20260925)),
          const Right<Failure, SplitSaveOutcome>(SplitSaveOk()),
        );
        expect((await splitRow('s1'))!.total, 60000);
      },
    );

    test('T10.29 · V7: judul disimpan dalam bentuk cleanText', () async {
      await penulis().commitSave(
        _req(_rata(90000), title: '  Warung   Bu  Tini '),
      );
      expect((await splitRow('s1'))!.title, 'Warung Bu Tini');
    });

    test(
      'T10.26 · nama teman = displayName → SplitSaveInvalid([duplicateName]), nol baris',
      () async {
        final r = await penulis().commitSave(
          _req(
            _rata(
              90000,
              orang: const [
                _aku,
                SplitParticipant(
                  id: 'p2',
                  name: 'devano',
                  isMe: false,
                  sharing: true,
                ),
              ],
            ),
          ),
        );
        expect(
          r,
          const Right<Failure, SplitSaveOutcome>(
            SplitSaveInvalid([SplitInvalidReason.duplicateName]),
          ),
        );
        expect(await db.select(db.splits).get(), isEmpty);
      },
    );
  });

  // Tambahan implementer (penanda review sebelum Task 10) — di luar T10.1–T10.29 plan.
  group('penanda review: celah kalkulator ↔ codec, atomisitas isSynced', () {
    test(
      'T10.30 · penanda (1): override aktif + diskon negatif lolos kalkulator tapi ditolak codec → '
      'ValidationFailure, nol tulisan',
      () async {
        const d = SplitDraft(
          mode: SplitMode.itemized,
          participants: [_aku, _raka],
          payerId: 'p1',
          items: [
            SplitItem(id: 'i1', name: 'nasi', amount: 30000, assignees: ['p1']),
            SplitItem(id: 'i2', name: 'mie', amount: 20000, assignees: ['p2']),
          ],
          discount: -5000,
          totalOverride: 60000,
        );
        // Prasyarat: kalkulator MELOLOSKAN draft ini (override aktif → helper tak
        // dinilai), jadi cek codec di writer satu-satunya penjaga.
        final ternormal = SplitCalculator.normalize(d);
        expect(ternormal.discount, -5000);
        expect(ternormal.totalOverride, 60000);
        expect(SplitCalculator.compute(ternormal).isValid, isTrue);
        final w = penulis();
        expect(
          await w.previewSave(_req(d)),
          const Left<Failure, SplitSaveOutcome>(ValidationFailure()),
        );
        expect(
          await w.commitSave(_req(d)),
          const Left<Failure, SplitSaveOutcome>(ValidationFailure()),
        );
        await pumpEventQueue();
        expect(await db.select(db.splits).get(), isEmpty);
        expect(await antrean(), isEmpty);
        expect(flush, 0);
      },
    );

    test(
      'T10.31 · penanda (3): sesi berganti setelah update parsial → isSynced=false ikut rollback '
      'bersama antrean',
      () async {
        await penulis().commitSave(_req(_rata(90000)));
        await catatManual(isSynced: true);
        await kosongkanAntrean();
        final userB = _User();
        when(() => userB.uid).thenReturn('u2');
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            beforeTransaction: () async {
              when(() => auth.currentUser).thenReturn(userB);
            },
          ),
        );
        final r = await w.commitSave(_req(_rata(120000)));
        expect(
          r,
          const Left<Failure, SplitSaveOutcome>(SessionChangedFailure()),
        );
        final tx = (await txRow('s1'))!;
        expect(tx.isSynced, isTrue);
        expect(tx.amount, 30000);
        expect((await splitRow('s1'))!.total, 90000);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T10.32 · penanda (4) + I2: override == helper + taxBp 5000 → sah di compute(d) DAN '
      'compute(normalize(d)) → tersimpan dengan total = override',
      () async {
        final bantu = SplitCalculator.hitungBantu(
          subtotal: 50000,
          taxBp: 5000,
          serviceBp: 0,
          discount: 0,
        );
        final d = SplitDraft(
          mode: SplitMode.itemized,
          participants: const [_aku, _raka],
          payerId: 'p1',
          items: const [
            SplitItem(id: 'i1', name: 'nasi', amount: 30000, assignees: ['p1']),
            SplitItem(id: 'i2', name: 'mie', amount: 20000, assignees: ['p2']),
          ],
          taxBp: 5000,
          totalOverride: bantu,
        );
        expect(SplitCalculator.compute(d).isValid, isTrue);
        expect(
          SplitCalculator.compute(SplitCalculator.normalize(d)).invalidReasons,
          isEmpty,
        );
        final w = penulis();
        const ok = Right<Failure, SplitSaveOutcome>(SplitSaveOk());
        expect(await w.previewSave(_req(d)), ok);
        expect(
          await db.select(db.splits).get(),
          isEmpty,
        ); // preview: nol tulisan
        expect(await w.commitSave(_req(d)), ok);
        final row = (await splitRow('s1'))!;
        expect(row.total, bantu);
        // Bp di luar 0..4000 akan ditolak rules: yang tersimpan wajib 0.
        final baca = SplitPayloadCodec.decode(
          jsonDecode(row.payload) as Map<String, dynamic>,
          columns: SplitColumns(
            mode: row.mode,
            paidByMe: row.paidByMe,
            total: row.total,
            myShare: row.myShare,
          ),
        );
        final tersimpan = (baca as SplitDecodeOk).payload.draft;
        expect([tersimpan.taxBp, tersimpan.totalOverride], [0, bantu]);
        expect(await antrean(), hasLength(1));
      },
    );
  });

  // Ronde R1 review Task 10 — cabang cermin presedensi E8/L5/V20 (Important 2),
  // kontrak Either commitSave (Minor 3–4), sisa K3b & K4 (Minor 5).
  group('R1: presedensi E8/L5/V20', () {
    test(
      'T10.33 · E8: izin hapus TAPI bagianku > 0 → update parsial, transaksi TIDAK dihapus',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await catatManual();
        await kosongkanAntrean();
        final r = await w.commitSave(_req(_rata(120000), hapusCatatan: true));
        expect(r, const Right<Failure, SplitSaveOutcome>(SplitSaveOk()));
        expect((await txRow('s1'))!.amount, 40000);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
          (SyncOperation.update, 'users/u1/transactions/split_s1'),
        ]);
      },
    );

    test(
      'T10.34 · E8: split talangi BARU (bagianku 0, belum tercatat) → Ok, bukan NeedsConfirm',
      () async {
        final d = _rata(90000, orang: const [_akuTalangi, _raka, _sinta]);
        final w = penulis();
        expect(
          await w.previewSave(_req(d)),
          const Right<Failure, SplitSaveOutcome>(SplitSaveOk()),
        );
        expect(
          await w.commitSave(_req(d)),
          const Right<Failure, SplitSaveOutcome>(SplitSaveOk()),
        );
        expect((await splitRow('s1'))!.myShare, 0);
        expect(await txRow('s1'), isNull);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
        ]);
      },
    );

    test(
      'T10.35 · L5: judul lama kosong & catatan null dihitung SAMA → catatan ikut judul baru',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000), title: ''));
        await catatManual(note: null);
        await w.commitSave(_req(_rata(90000), title: 'Warung'));
        expect((await txRow('s1'))!.note, 'Warung');
      },
    );

    test(
      'T10.36 · V20 di previewSave: dipindah ke depan ditolak; dayKey lama yang di depan boleh',
      () async {
        final w = penulis();
        expect(
          await w.previewSave(_req(_rata(90000), dayKey: 20260925)),
          const Left<Failure, SplitSaveOutcome>(ValidationFailure()),
        );
        await db
            .into(db.splits)
            .insert(
              SplitsCompanion.insert(
                id: 's1',
                title: 'Warung',
                dayKey: 20260925,
                mode: 'equal',
                total: 90000,
                myShare: 30000,
                paidByMe: true,
                payload: '{}',
                createdAt: DateTime(2026, 9, 24),
                updatedAt: DateTime(2026, 9, 24),
              ),
            );
        expect(
          await w.previewSave(_req(_rata(60000), dayKey: 20260925)),
          const Right<Failure, SplitSaveOutcome>(SplitSaveOk()),
        );
        expect((await splitRow('s1'))!.total, 90000);
        expect(await antrean(), isEmpty);
      },
    );
  });

  group('R1: kontrak Either commitSave', () {
    test(
      'T10.37 · payerId asing → Left(CacheFailure) di previewSave & commitSave, tak melempar, nol tulisan',
      () async {
        const d = SplitDraft(
          mode: SplitMode.equal,
          participants: [_aku, _raka, _sinta],
          payerId: 'pX',
          equalTotal: 90000,
        );
        final w = penulis();
        expect(
          await w.previewSave(_req(d)),
          const Left<Failure, SplitSaveOutcome>(CacheFailure()),
        );
        expect(
          await w.commitSave(_req(d)),
          const Left<Failure, SplitSaveOutcome>(CacheFailure()),
        );
        await pumpEventQueue();
        expect(await db.select(db.splits).get(), isEmpty);
        expect(await antrean(), isEmpty);
        expect(flush, 0);
      },
    );

    test(
      'T10.38 · draft tanpa Aku → Left(CacheFailure) di previewSave & commitSave, tak melempar, nol tulisan',
      () async {
        final d = _rata(
          90000,
          orang: const [
            SplitParticipant(
              id: 'p1',
              name: 'Xena',
              isMe: false,
              sharing: true,
            ),
            _raka,
            _sinta,
          ],
        );
        final w = penulis();
        expect(
          await w.previewSave(_req(d)),
          const Left<Failure, SplitSaveOutcome>(CacheFailure()),
        );
        expect(
          await w.commitSave(_req(d)),
          const Left<Failure, SplitSaveOutcome>(CacheFailure()),
        );
        expect(await db.select(db.splits).get(), isEmpty);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T10.39 · requestFlush melempar SINKRON setelah commit → tetap Right(Ok), data tertulis',
      () async {
        final w = penulis(requestFlush: () => throw Exception('putus sinkron'));
        final r = await w.commitSave(_req(_rata(90000)));
        await pumpEventQueue();
        expect(r, const Right<Failure, SplitSaveOutcome>(SplitSaveOk()));
        expect(await splitRow('s1'), isNotNull);
        expect((await antrean()).map((e) => (e.operation, e.collectionPath)), [
          (SyncOperation.create, 'users/u1/splits/s1'),
        ]);
      },
    );
  });

  group('R1: sisa K4 & K3b', () {
    test(
      'T10.40 · K4: epoch naik DI DALAM transaksi setelah tulis split → rollback total',
      () async {
        final w = penulis(
          hooks: SplitLedgerDebugHooks(
            afterSplitWrite: () async {
              db.sessionEpoch++;
            },
          ),
        );
        final r = await w.commitSave(_req(_rata(90000)));
        expect(
          r,
          const Left<Failure, SplitSaveOutcome>(SessionChangedFailure()),
        );
        expect(await db.select(db.splits).get(), isEmpty);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T10.41 · K3b: updatedAt transaksi digeser; tanggal di hari yang sama TAK dihitung ulang (detik bertahan)',
      () async {
        final w = penulis();
        await w.commitSave(_req(_rata(90000)));
        await catatManual(date: DateTime(2026, 9, 24, 12, 15, 33));
        clock.at = DateTime(2026, 9, 24, 20);
        await w.commitSave(_req(_rata(120000)));
        final tx = (await txRow('s1'))!;
        expect(tx.amount, 40000);
        expect(tx.updatedAt, DateTime(2026, 9, 24, 20));
        expect(tx.date, DateTime(2026, 9, 24, 12, 15, 33));
      },
    );
  });

  group('Task 14A · segel, try, saringan', () {
    test(
      'T14A.23 · PB1: sapuan lalu commit dengan uid SAMA → NotSignedIn, nol baris, nol antrean',
      () async {
        await db.clearAllLocalData();
        final r = await penulis().commitSave(_req(_rata(90000)));
        expect(r, const Left<Failure, SplitSaveOutcome>(NotSignedInFailure()));
        expect(await db.select(db.splits).get(), isEmpty);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T14A.24 · bind sesudah sapuan membuka segel → commit berhasil',
      () async {
        await db.clearAllLocalData();
        await DataOwnerGuard(
          db: db,
          auth: auth,
          onForeignDataCleared: () async {},
        ).bindCurrentUser();
        final r = await penulis().commitSave(_req(_rata(90000)));
        expect(r, const Right<Failure, SplitSaveOutcome>(SplitSaveOk()));
        expect(await splitRow('s1'), isNotNull);
        expect(await antrean(), hasLength(1));
      },
    );

    test('T14A.25 · commitSave: currentUser melempar → CacheFailure', () async {
      final w = penulis();
      when(() => auth.currentUser).thenThrow(StateError('auth rusak'));
      expect(
        await w.commitSave(_req(_rata(90000))),
        const Left<Failure, SplitSaveOutcome>(CacheFailure()),
      );
    });

    late List<Object> dicatat;
    setUp(() => dicatat = []);
    void catat(Object e, StackTrace _) => dicatat.add(e);

    void tanpaIsi({Pattern? memuat}) {
      expect(dicatat, hasLength(1));
      final teks = dicatat.single.toString();
      expect(teks, isNot(contains('Budi')));
      expect(teks, contains(memuat ?? 'galat tanpa isi'));
    }

    test(
      'T14A.26 · flush gagal tersaring, baik sinkron maupun asinkron',
      () async {
        for (final Future<void> Function() flushGagal in [
          () => throw _GalatBocor(),
          () async => throw _GalatBocor(),
        ]) {
          dicatat.clear();
          final r = await penulis(
            requestFlush: flushGagal,
            recordError: catat,
          ).commitSave(_req(_rata(90000)));
          await pumpEventQueue();
          expect(r.isRight(), isTrue);
          tanpaIsi();
        }
      },
    );

    test('T14A.27 · previewSave: galat tersaring', () async {
      final r = await penulis(
        recordError: catat,
        jam: _JamBocor(),
      ).previewSave(_req(_rata(90000)));
      expect(r, const Left<Failure, SplitSaveOutcome>(CacheFailure()));
      tanpaIsi();
    });

    test(
      'T14A.28 · commitSave: SqliteException asli (memuat judul & nama teman) tersaring',
      () async {
        await db.customStatement(
          'CREATE TRIGGER penuh BEFORE INSERT ON splits '
          "BEGIN SELECT RAISE(ABORT, 'disk penuh'); END",
        );
        final r = await penulis(
          recordError: catat,
        ).commitSave(_req(_rata(90000), title: 'Budi Warung'));
        expect(r, const Left<Failure, SplitSaveOutcome>(CacheFailure()));
        tanpaIsi(memuat: 'SqliteException');
        expect(dicatat.single.toString(), isNot(contains('Raka')));
      },
    );

    test('T14A.41 · M4: turunan Error (StateError) juga tersaring', () async {
      await penulis(
        recordError: catat,
        hooks: SplitLedgerDebugHooks(
          beforeTransaction: () => throw StateError('Budi'),
        ),
      ).commitSave(_req(_rata(90000)));
      tanpaIsi();
    });

    test('T14A.29 · FirebaseException diteruskan utuh', () async {
      final galat = FirebaseException(plugin: 'firestore', code: 'unavailable');
      await penulis(
        recordError: catat,
        hooks: SplitLedgerDebugHooks(beforeTransaction: () => throw galat),
      ).commitSave(_req(_rata(90000)));
      expect(dicatat.single, same(galat));
    });

    test(
      'T14A.30 · penolakan codec mencatat kode tetap, bukan nama teman',
      () async {
        final r = await penulis(recordError: catat).commitSave(
          _req(
            _rata(
              90000,
              orang: [
                _aku,
                SplitParticipant(
                  id: 'p2',
                  name: 'Budi' * 20,
                  isMe: false,
                  sharing: true,
                ),
              ],
            ),
          ),
        );
        expect(r, const Left<Failure, SplitSaveOutcome>(ValidationFailure()));
        tanpaIsi(memuat: 'payload ditolak codec: nama teman');
      },
    );
  });
}
