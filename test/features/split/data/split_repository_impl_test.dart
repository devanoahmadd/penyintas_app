import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/data/datasources/split_remote_datasource.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/data/repositories/split_repository_impl.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';

import '../split_test_fixtures.dart';

class _Remote extends Mock implements SplitRemoteDatasource {}

class _Net extends Mock implements NetworkInfo {}

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Local extends Mock implements SplitLocalDatasource {}

/// Datasource nyata yang HANYA gagal menulis status (Future gagal, bukan
/// lemparan sinkron) - menguji bahwa repository meng-`await` tulisannya.
class _LocalGagalTulis extends SplitLocalDatasourceImpl {
  _LocalGagalTulis(super.db);

  @override
  Future<void> setPayloadState(String id, SplitPayloadState state) =>
      Future.error(StateError('db'));
}

SplitSaveRequest _req(int total, {String id = 's1'}) => SplitSaveRequest(
  id: id,
  title: 'Warung',
  dayKey: 20260924,
  draft: SplitDraft(
    mode: SplitMode.equal,
    participants: const [
      SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
      SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
      SplitParticipant(id: 'p3', name: 'Sinta', isMe: false, sharing: true),
    ],
    payerId: 'p1',
    equalTotal: total,
  ),
  displayName: 'Devano',
);

void main() {
  late AppDatabase db;
  late SplitRepositoryImpl repo;
  late SplitRepositoryImpl Function(SplitLocalDatasource) repoDengan;
  final dicatat = <String>[];

  setUp(() {
    dicatat.clear();
    db = AppDatabase(NativeDatabase.memory());
    final auth = _Auth();
    final user = _User();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    final net = _Net();
    when(() => net.isConnected).thenAnswer((_) async => true);
    final session = SessionGuard(db: db, auth: auth);
    repoDengan = (local) => SplitRepositoryImpl(
      local: local,
      remote: _Remote(),
      writer: SplitLedgerWriter(
        db: db,
        session: session,
        clock: FixedClock(DateTime(2026, 9, 24, 19, 30)),
        requestFlush: () async {},
      ),
      network: net,
      session: session,
      recordError: (e, _) => dicatat.add('$e'),
    );
    repo = repoDengan(SplitLocalDatasourceImpl(db));
  });
  tearDown(() => db.close());

  Future<void> simpan(SplitModel m) =>
      db.into(db.splits).insert(m.toCompanion());
  Future<void> catat(String splitId, String category, DateTime createdAt) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          txId: 'split_$splitId',
          amount: 30000,
          category: category,
          type: 'expense',
          date: createdAt,
          createdAt: createdAt,
          updatedAt: createdAt,
          sourceSplitId: Value(splitId),
        ),
      );

  test(
    'T13.1 · watchSplits memetakan header (Right) dari datasource',
    () async {
      await simpan(splitRata(id: 's1'));
      final r = await repo.watchSplits().first;
      expect(r.getOrElse(() => []).single.id, 's1');
    },
  );

  test(
    'T13.2 · watchSplit: Missing / Loaded / Unopenable (versi baru & JSON rusak)',
    () async {
      expect(
        (await repo.watchSplit('x').first).getOrElse(
          () => throw StateError(''),
        ),
        const SplitMissing(),
      );
      await simpan(splitRata(id: 'ok'));
      expect(
        (await repo.watchSplit('ok').first).getOrElse(
          () => throw StateError(''),
        ),
        isA<SplitLoaded>(),
      );
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'baru',
            ).toCompanion().copyWith(payloadState: const Value(1)),
          );
      expect(
        (await repo.watchSplit('baru').first).getOrElse(
          () => throw StateError(''),
        ),
        isA<SplitUnopenable>(),
      );
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'rusak',
            ).toCompanion().copyWith(payload: const Value('{x')),
          );
      expect(
        (await repo.watchSplit('rusak').first).getOrElse(
          () => throw StateError(''),
        ),
        isA<SplitUnopenable>().having(
          (u) => u.header.payloadState,
          'header.payloadState',
          SplitPayloadState.corrupt,
        ),
      );
    },
  );

  test('T13.3 · default awal: Rata + "food" (S-C7)', () async {
    expect(
      (await repo.getDefaults()).getOrElse(() => throw StateError('')),
      const SplitDefaults(mode: SplitMode.equal, category: 'food'),
    );
  });

  test(
    'T13.4 · default turunan: kategori tercatat terbaru yang masih expense',
    () async {
      await catat('a', 'food', DateTime(2026, 9, 20));
      await catat('b', 'transport', DateTime(2026, 9, 24));
      expect(
        (await repo.getDefaults())
            .getOrElse(() => throw StateError(''))
            .category,
        'transport',
      );
    },
  );

  test(
    'T13.5 · E25: kategori terakhir dihapus → "food"; "food" dihapus → expense pertama sortOrder; income tak pernah',
    () async {
      await catat(
        'a',
        'income',
        DateTime(2026, 9, 24),
      ); // bukan expense → dilewati
      expect(
        (await repo.getDefaults())
            .getOrElse(() => throw StateError(''))
            .category,
        'food',
      );
      await (db.delete(
        db.categories,
      )..where((c) => c.slug.equals('food'))).go();
      expect(
        (await repo.getDefaults())
            .getOrElse(() => throw StateError(''))
            .category,
        'transport',
      );
    },
  );

  test(
    'T13.6 · saran nama: 50 split terbaru saja; unik case-insensitive ejaan TERBARU; urut terbaru',
    () async {
      await simpan(
        splitRata(
          id: 'tua',
          teman: const ['Zaki'],
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
      for (var i = 0; i < 49; i++) {
        await simpan(
          splitRata(
            id: 'x$i',
            teman: const ['Raka'],
            updatedAt: DateTime(2026, 2, 1).add(Duration(hours: i)),
          ),
        );
      }
      await simpan(
        splitRata(
          id: 'terbaru',
          teman: const ['raka', 'Sinta'],
          updatedAt: DateTime(2026, 9, 24),
        ),
      );
      final s = (await repo.getNameSuggestions(
        excludeNameKeys: const {},
      )).getOrElse(() => []);
      expect(s, ['raka', 'Sinta']);
    },
  );

  test(
    'T13.7 · saran nama: maks 12; nama di draft dikecualikan; payload rusak dilewati diam-diam',
    () async {
      final nama = [for (var i = 0; i < 15; i++) 'Teman$i'];
      await simpan(
        splitRata(
          id: 'a',
          teman: nama,
          total: 160000,
          updatedAt: DateTime(2026, 9, 1),
        ),
      );
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'rusak',
              updatedAt: DateTime(2026, 9, 24),
            ).toCompanion().copyWith(payload: const Value('{x')),
          );
      final s = (await repo.getNameSuggestions(
        excludeNameKeys: const {'teman0'},
      )).getOrElse(() => []);
      expect(s, hasLength(12));
      expect(s.first, 'Teman1');
    },
  );

  test(
    'T13.8 · E26: sapuan logout → default & saran kembali kosong (tabel tersapu allTables)',
    () async {
      await simpan(splitRata(id: 'a'));
      await catat('a', 'transport', DateTime(2026, 9, 24));
      await db.clearAllLocalData();
      expect(
        (await repo.getDefaults()).getOrElse(() => throw StateError('')),
        const SplitDefaults(mode: SplitMode.equal, category: 'food'),
      );
      expect(
        (await repo.getNameSuggestions(
          excludeNameKeys: const {},
        )).getOrElse(() => ['x']),
        isEmpty,
      );
    },
  );

  test(
    'T13.9 · re-evaluasi: hanya baris ≠ ok yang di-decode; "versi lebih baru" yang kini dikenal → pulih',
    () async {
      await simpan(splitRata(id: 'ok'));
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'baru',
            ).toCompanion().copyWith(payloadState: const Value(1)),
          );
      final awal = SplitPayloadCodec.debugDecodeCount;
      expect((await repo.reevaluatePayloadStates()).getOrElse(() => -1), 1);
      expect(SplitPayloadCodec.debugDecodeCount, awal + 1);
      final row = await (db.select(
        db.splits,
      )..where((t) => t.id.equals('baru'))).getSingle();
      expect(
        SplitPayloadState.fromCode(row.payloadState),
        SplitPayloadState.ok,
      );
    },
  );
  // ── Tambahan di luar brief: kunci pendelegasian ke writer, rantai default,
  // cabang galat → Left, dan hitungan evaluasi ulang. ──

  Future<List<Split>> semuaSplit() => db.select(db.splits).get();
  Future<List<SyncQueueData>> antrean() => db.select(db.syncQueue).get();
  Future<Transaction?> txRow(String splitId) => (db.select(
    db.transactions,
  )..where((t) => t.txId.equals('split_$splitId'))).getSingleOrNull();

  test(
    'T13.14 · previewSave mendelegasi ke writer: sah → SplitSaveOk dan NOL tulisan',
    () async {
      final r = await repo.previewSave(_req(90000));
      expect(r, const Right<Failure, SplitSaveOutcome>(SplitSaveOk()));
      expect(await semuaSplit(), isEmpty);
      expect(await antrean(), isEmpty);
    },
  );

  test(
    'T13.15 · commitSave mendelegasi ke writer: baris split tertulis dan diantrekan',
    () async {
      final r = await repo.commitSave(_req(90000));
      expect(r, const Right<Failure, SplitSaveOutcome>(SplitSaveOk()));
      expect((await semuaSplit()).map((e) => e.id), ['s1']);
      expect((await antrean()).map((e) => e.collectionPath), [
        'users/u1/splits/s1',
      ]);
    },
  );

  test(
    'T13.16 · recordMyShare meneruskan splitId & kategori (tetangga s1 tak tersentuh)',
    () async {
      await repo.commitSave(_req(90000));
      await repo.commitSave(_req(60000, id: 's2'));
      final r = await repo.recordMyShare(splitId: 's2', category: 'transport');
      expect(
        r,
        const Right<Failure, RecordShareOutcome>(RecordShareOutcome.recorded),
      );
      expect((await txRow('s2'))!.category, 'transport');
      expect(await txRow('s1'), isNull);
    },
  );

  test(
    'T13.17 · deleteSplit alsoDeleteTx=true: split & transaksi tertaut terhapus, snapshot memuat transaksi; tetangga utuh',
    () async {
      for (final id in ['s1', 's2']) {
        await repo.commitSave(_req(90000, id: id));
        await repo.recordMyShare(splitId: id, category: 'food');
      }
      final snap = (await repo.deleteSplit(
        splitId: 's2',
        alsoDeleteTx: true,
      )).getOrElse(() => throw StateError(''));
      expect(snap.split.id, 's2');
      expect(snap.transaction, isNotNull);
      expect((await semuaSplit()).map((e) => e.id), ['s1']);
      expect(await txRow('s2'), isNull);
      expect(await txRow('s1'), isNotNull);
    },
  );

  test(
    'T13.18 · deleteSplit alsoDeleteTx=false: transaksi tertaut bertahan, snapshot tanpa transaksi',
    () async {
      await repo.commitSave(_req(90000));
      await repo.recordMyShare(splitId: 's1', category: 'food');
      final snap = (await repo.deleteSplit(
        splitId: 's1',
        alsoDeleteTx: false,
      )).getOrElse(() => throw StateError(''));
      expect(snap.transaction, isNull);
      expect(await semuaSplit(), isEmpty);
      expect(await txRow('s1'), isNotNull);
    },
  );

  test('T13.19 · undoDeleteSplit memulihkan baris yang dihapus', () async {
    await repo.commitSave(_req(90000));
    final snap = (await repo.deleteSplit(
      splitId: 's1',
      alsoDeleteTx: false,
    )).getOrElse(() => throw StateError(''));
    expect(await semuaSplit(), isEmpty);
    expect(await repo.undoDeleteSplit(snap), const Right<Failure, Unit>(unit));
    expect((await semuaSplit()).map((e) => e.id), ['s1']);
  });

  test(
    'T13.20 · watchSplit memuat status tercatat & header; Unopenable membawa header barisnya',
    () async {
      await simpan(splitRata(id: 'a'));
      await catat('a', 'food', DateTime(2026, 9, 24));
      await simpan(splitRata(id: 'b'));
      final a =
          (await repo.watchSplit('a').first).getOrElse(
                () => throw StateError(''),
              )
              as SplitLoaded;
      expect(a.record.header.id, 'a');
      expect(a.record.header.isRecorded, isTrue);
      expect(a.record.header.payloadState, SplitPayloadState.ok);
      expect(a.record.payload.draft.participants, hasLength(3));
      final b =
          (await repo.watchSplit('b').first).getOrElse(
                () => throw StateError(''),
              )
              as SplitLoaded;
      expect(b.record.header.isRecorded, isFalse);

      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'baru',
            ).toCompanion().copyWith(payloadState: const Value(1)),
          );
      final baru =
          (await repo.watchSplit('baru').first).getOrElse(
                () => throw StateError(''),
              )
              as SplitUnopenable;
      expect(baru.header.id, 'baru');
      expect(baru.header.payloadState, SplitPayloadState.newerVersion);
    },
  );

  test('T13.21 · default mode mengikuti split ber-createdAt terbaru', () async {
    await simpan(splitRata(id: 'tua', createdAt: DateTime(2026, 9, 20)));
    await db
        .into(db.splits)
        .insert(
          splitRata(
            id: 'baru',
            createdAt: DateTime(2026, 9, 24),
          ).toCompanion().copyWith(mode: Value(SplitMode.itemized.wire)),
        );
    expect(
      (await repo.getDefaults()).getOrElse(() => throw StateError('')).mode,
      SplitMode.itemized,
    );
  });

  test(
    'T13.22 · E25: tanpa riwayat valid, "food" menang atas expense ber-sortOrder lebih kecil',
    () async {
      await (db.update(db.categories)..where((c) => c.slug.equals('transport')))
          .write(const CategoriesCompanion(sortOrder: Value(-1)));
      await catat('a', 'income', DateTime(2026, 9, 24));
      expect(
        (await repo.getDefaults())
            .getOrElse(() => throw StateError(''))
            .category,
        'food',
      );
    },
  );

  test(
    'T13.23 · E25: kategori tercatat yang kini terhapus tak dipakai → "food"',
    () async {
      await catat('a', 'shopping', DateTime(2026, 9, 24));
      await (db.delete(
        db.categories,
      )..where((c) => c.slug.equals('shopping'))).go();
      expect(
        (await repo.getDefaults())
            .getOrElse(() => throw StateError(''))
            .category,
        'food',
      );
    },
  );

  test(
    'T13.24 · E25: tanpa satu pun kategori expense → kategori null (Right, bukan galat)',
    () async {
      await (db.delete(
        db.categories,
      )..where((c) => c.type.equals('expense'))).go();
      expect(
        await repo.getDefaults(),
        const Right<Failure, SplitDefaults>(
          SplitDefaults(mode: SplitMode.equal, category: null),
        ),
      );
    },
  );

  test(
    'T13.25 · re-evaluasi: hanya status yang BERUBAH dihitung & ditulis; baris ok tak disentuh',
    () async {
      Future<void> sisip(String id, int state, String? payload) {
        final m = splitRata(id: id);
        return db
            .into(db.splits)
            .insert(
              m.toCompanion().copyWith(
                payloadState: Value(state),
                payload: Value(payload ?? m.payloadJson),
              ),
            );
      }

      await sisip('pulih', 1, null); // payload sah → ok
      await sisip('tetap', 2, '{x'); // masih rusak → tak berubah
      await sisip('bergeser', 1, '{x'); // 1 → 2
      await sisip('okrusak', 0, '{x'); // status ok: bukan target evaluasi
      expect(
        await repo.reevaluatePayloadStates(),
        const Right<Failure, int>(2),
      );
      Future<int> kode(String id) async => (await (db.select(
        db.splits,
      )..where((t) => t.id.equals(id))).getSingle()).payloadState;
      expect(await kode('pulih'), 0);
      expect(await kode('tetap'), 2);
      expect(await kode('bergeser'), 2);
      expect(await kode('okrusak'), 0);
    },
  );

  group('galat datasource → Left(CacheFailure) tanpa melempar', () {
    test('T13.26 · getDefaults', () async {
      final local = _Local();
      when(() => local.latestMode()).thenThrow(StateError('db'));
      expect(
        await repoDengan(local).getDefaults(),
        const Left<Failure, SplitDefaults>(CacheFailure()),
      );
    });

    test('T13.27 · getNameSuggestions', () async {
      final local = _Local();
      when(
        () => local.recentByUpdatedAt(any()),
      ).thenAnswer((_) => Future.error(StateError('db')));
      expect(
        await repoDengan(local).getNameSuggestions(excludeNameKeys: const {}),
        const Left<Failure, List<String>>(CacheFailure()),
      );
    });

    test('T13.28 · reevaluatePayloadStates', () async {
      final local = _Local();
      when(
        () => local.rowsNeedingReevaluation(),
      ).thenAnswer((_) => Future.error(StateError('db')));
      expect(
        await repoDengan(local).reevaluatePayloadStates(),
        const Left<Failure, int>(CacheFailure()),
      );
    });

    test(
      'T13.29 · galat stream watchSplits & watchSplit jadi satu Left',
      () async {
        final local = _Local();
        when(
          () => local.watchHeaders(),
        ).thenAnswer((_) => Stream.error(StateError('db')));
        when(
          () => local.watchById(any()),
        ).thenAnswer((_) => Stream.error(StateError('db')));
        final r = repoDengan(local);
        expect(
          await r.watchSplits().first,
          const Left<Failure, Object>(CacheFailure()),
        );
        expect(
          await r.watchSplit('x').first,
          const Left<Failure, Object>(CacheFailure()),
        );
      },
    );
  });

  test(
    'M3 · §7.2: galat memuat isi (judul/nama) di semua jalur baca → yang direkam TANPA isi',
    () async {
      const isi = FormatException('payload', '{"title":"Warung Bu Tini"}');
      expect(isi.toString(), contains('Warung Bu Tini')); // prasyarat
      final local = _Local();
      when(() => local.latestMode()).thenThrow(isi);
      when(
        () => local.recentByUpdatedAt(any()),
      ).thenAnswer((_) => Future.error(isi));
      when(
        () => local.rowsNeedingReevaluation(),
      ).thenAnswer((_) => Future.error(isi));
      when(() => local.watchHeaders()).thenAnswer((_) => Stream.error(isi));
      final r = repoDengan(local);
      await r.getDefaults();
      await r.getNameSuggestions(excludeNameKeys: const {});
      await r.reevaluatePayloadStates();
      await r.watchSplits().first;
      expect(dicatat, hasLength(4));
      for (final c in dicatat) {
        expect(c, contains('FormatException'));
        expect(c, isNot(contains('Warung Bu Tini')));
      }
    },
  );

  // ── Ronde R1: I1 (header Unopenable jujur) dan m1-m3 dari review. ──

  Future<SplitLoad> muat(String id) async => (await repo.watchSplit(id).first)
      .getOrElse(() => throw StateError('baris $id'));

  /// Payload sah yang dinaikkan ke `v = 2` (versi lebih baru dari app ini).
  SplitModel splitPayloadV2(String id) {
    final dasar = splitRata(id: id);
    final peta = jsonDecode(dasar.payloadJson) as Map<String, dynamic>;
    peta['v'] = 2;
    return SplitModel(
      id: dasar.id,
      title: dasar.title,
      dayKey: dasar.dayKey,
      mode: dasar.mode,
      total: dasar.total,
      myShare: dasar.myShare,
      paidByMe: dasar.paidByMe,
      payloadJson: jsonEncode(peta),
      payloadState: SplitPayloadState.ok,
      createdAt: dasar.createdAt,
      updatedAt: dasar.updatedAt,
    );
  }

  test(
    'T13.43 · I1: kolom ok + payload v=2 -> Unopenable ber-header newerVersion (bukan ok); kolom lain tetap terbawa',
    () async {
      await simpan(splitPayloadV2('v2'));
      await catat('v2', 'food', DateTime(2026, 9, 24));
      final u = await muat('v2') as SplitUnopenable;
      expect(u.header.payloadState, SplitPayloadState.newerVersion);
      expect(u.header.id, 'v2');
      expect(u.header.title, 'Warung');
      expect(u.header.total, 90000);
      expect(u.header.isRecorded, isTrue);
    },
  );

  test(
    'T13.44 · I1: kolom ok + payload rusak -> Unopenable ber-header corrupt (bukan ok); isRecorded tetap terbawa',
    () async {
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'rusak',
            ).toCompanion().copyWith(payload: const Value('{x')),
          );
      await catat('rusak', 'food', DateTime(2026, 9, 24));
      final u = await muat('rusak') as SplitUnopenable;
      expect(u.header.payloadState, SplitPayloadState.corrupt);
      expect(u.header.isRecorded, isTrue);
    },
  );

  test(
    'T13.45 · cabang kolom != ok tak berubah: header memakai nilai KOLOM tanpa decode (kolom 1 + payload rusak tetap newerVersion; kolom 2 + payload sah tetap corrupt)',
    () async {
      await db
          .into(db.splits)
          .insert(
            splitRata(id: 'k1').toCompanion().copyWith(
              payloadState: const Value(1),
              payload: const Value('{x'),
            ),
          );
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'k2',
            ).toCompanion().copyWith(payloadState: const Value(2)),
          );
      final awal = SplitPayloadCodec.debugDecodeCount;
      final k1 = await muat('k1') as SplitUnopenable;
      final k2 = await muat('k2') as SplitUnopenable;
      expect(k1.header.payloadState, SplitPayloadState.newerVersion);
      expect(k2.header.payloadState, SplitPayloadState.corrupt);
      expect(SplitPayloadCodec.debugDecodeCount, awal);
    },
  );

  test(
    'T13.46 · watchSplits SENGAJA memakai nilai kolom tanpa decode (R1): kolom ok + payload rusak tetap ok',
    () async {
      await simpan(splitRata(id: 'sah'));
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'rusak',
            ).toCompanion().copyWith(payload: const Value('{x')),
          );
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'k1',
            ).toCompanion().copyWith(payloadState: const Value(1)),
          );
      final awal = SplitPayloadCodec.debugDecodeCount;
      final header = {
        for (final h in (await repo.watchSplits().first).getOrElse(() => []))
          h.id: h.payloadState,
      };
      expect(header, {
        'sah': SplitPayloadState.ok,
        'rusak': SplitPayloadState.ok,
        'k1': SplitPayloadState.newerVersion,
      });
      expect(SplitPayloadCodec.debugDecodeCount, awal);
    },
  );

  test(
    'T13.47 · m1: watchSplits - galat stream jadi Left, data berikutnya tetap tiba (langganan tidak mati)',
    () async {
      final c = StreamController<List<SplitHeader>>();
      addTearDown(c.close);
      final local = _Local();
      when(() => local.watchHeaders()).thenAnswer((_) => c.stream);
      final hasil = <Either<Failure, List<SplitHeader>>>[];
      final sub = repoDengan(local).watchSplits().listen(hasil.add);
      addTearDown(sub.cancel);
      c.addError(StateError('db'));
      c.add(const <SplitHeader>[]);
      await pumpEventQueue();
      expect(hasil, hasLength(2));
      expect(hasil[0], const Left<Failure, List<SplitHeader>>(CacheFailure()));
      expect(hasil[1].isRight(), isTrue);
    },
  );

  test(
    'T13.48 · m1: watchSplit - galat stream jadi Left, data berikutnya tetap tiba (langganan tidak mati)',
    () async {
      final c = StreamController<(SplitModel, bool)?>();
      addTearDown(c.close);
      final local = _Local();
      when(() => local.watchById(any())).thenAnswer((_) => c.stream);
      final hasil = <Either<Failure, SplitLoad>>[];
      final sub = repoDengan(local).watchSplit('x').listen(hasil.add);
      addTearDown(sub.cancel);
      c.addError(StateError('db'));
      c.add(null);
      await pumpEventQueue();
      expect(hasil, hasLength(2));
      expect(hasil[0], const Left<Failure, SplitLoad>(CacheFailure()));
      expect(hasil[1], const Right<Failure, SplitLoad>(SplitMissing()));
    },
  );

  test(
    'T13.49 · m2: saran nama membandingkan lewat nameKey - ZWJ/ZWNJ dibuang dari kunci (nama tersimpan selalu rapi: codec menolak spasi ganda)',
    () async {
      await simpan(
        splitRata(id: 'a', teman: const ['Ra\u200Dsi', 'Ti\u200Cka', 'Dina']),
      );
      final s = (await repo.getNameSuggestions(
        excludeNameKeys: const {'rasi', 'tika'},
      )).getOrElse(() => []);
      expect(s, ['Dina']);
    },
  );

  test(
    'T13.50 · m2: saran nama - ejaan berbeda hanya karena ZWJ dianggap satu orang (ejaan terbaru menang)',
    () async {
      await simpan(
        splitRata(
          id: 'lama',
          teman: const ['Sinta'],
          updatedAt: DateTime(2026, 9, 1),
        ),
      );
      await simpan(
        splitRata(
          id: 'baru',
          teman: const ['Sin\u200Dta'],
          updatedAt: DateTime(2026, 9, 24),
        ),
      );
      final s = (await repo.getNameSuggestions(
        excludeNameKeys: const {},
      )).getOrElse(() => []);
      expect(s, ['Sin\u200Dta']);
    },
  );

  test(
    'T13.51 · m3: galat tulis setPayloadState (Future gagal) -> Left(CacheFailure), bukan error tak tertangani',
    () async {
      await db
          .into(db.splits)
          .insert(
            splitRata(
              id: 'baru',
            ).toCompanion().copyWith(payloadState: const Value(1)),
          );
      expect(
        await repoDengan(_LocalGagalTulis(db)).reevaluatePayloadStates(),
        const Left<Failure, int>(CacheFailure()),
      );
    },
  );

  group('#303 — sapuan logout bukan "split sudah dihapus"', () {
    Future<List<SplitLoad>> pantau(String id) async {
      final hasil = <SplitLoad>[];
      final sub = repo.watchSplit(id).listen((r) => r.fold((_) {}, hasil.add));
      addTearDown(sub.cancel);
      await pumpEventQueue();
      return hasil;
    }

    test(
      'Q1 · split tampil lalu data disapu → TAK memancarkan SplitMissing',
      () async {
        await repo.commitSave(_req(90000));
        final hasil = await pantau('s1');
        expect(hasil.single, isA<SplitLoaded>());

        await db.clearAllLocalData();
        await pumpEventQueue();
        expect(hasil.whereType<SplitMissing>(), isEmpty);
      },
    );

    test(
      'Q2 · hapus sungguhan selagi login → SplitMissing tetap terpancar',
      () async {
        await repo.commitSave(_req(90000));
        final hasil = await pantau('s1');

        await repo.deleteSplit(splitId: 's1', alsoDeleteTx: false);
        await pumpEventQueue();
        expect(hasil.last, const SplitMissing());
      },
    );

    test(
      'Q3 · emisi PERTAMA diteruskan walau sesi tersegel (`.first` tak menggantung)',
      () async {
        db.sessionSealed = true;
        final r = await repo
            .watchSplit('tak-ada')
            .first
            .timeout(const Duration(seconds: 2));
        expect(r, const Right<Failure, SplitLoad>(SplitMissing()));
      },
    );
  });
}
