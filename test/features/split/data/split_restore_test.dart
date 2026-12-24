import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:dartz/dartz.dart' hide Order;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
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
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/data/repositories/split_repository_impl.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

import '../split_test_fixtures.dart';

class _Net extends Mock implements NetworkInfo {}

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

/// Remote palsu: dokumen sudah terurut id; bisa disuntik galat & kait per halaman.
class _Remote implements SplitRemoteDatasource {
  _Remote(this.docs);
  final List<SplitRemoteDoc> docs;
  final panggilan = <String?>[];
  final panggilanBertahap = <int>[];
  final kursorBertahap = <SplitRemoteDoc?>[];
  final uidFetch = <String>[];
  int gagalPadaHalaman = -1;
  int gagalBertahapPadaHalaman = -1;
  Future<void> Function(int nomorHalaman)? sebelumHalaman;

  /// V5 — meniru `where serverUpdatedAt >= since` + urut (ts, id) + kursor dokumen.
  @override
  Future<List<SplitRemoteDoc>> fetchChangedSince(
    String uid, {
    required int sinceMs,
    SplitRemoteDoc? after,
    int limit = kSplitRestorePageSize,
  }) async {
    panggilanBertahap.add(sinceMs);
    kursorBertahap.add(after);
    if (panggilanBertahap.length == gagalBertahapPadaHalaman) {
      throw Exception('putus');
    }
    int banding(SplitRemoteDoc a, SplitRemoteDoc b) {
      final t = a.serverUpdatedAtMs!.compareTo(b.serverUpdatedAtMs!);
      return t != 0 ? t : a.id.compareTo(b.id);
    }

    final urut = docs.where((d) => d.serverUpdatedAtMs! >= sinceMs).toList()
      ..sort(banding);
    final mulai = after == null
        ? 0
        : urut.indexWhere((d) => banding(d, after) > 0);
    if (mulai < 0) return const [];
    return urut.sublist(mulai, (mulai + limit).clamp(0, urut.length));
  }

  @override
  Future<List<SplitRemoteDoc>> fetchPage(
    String uid, {
    String? startAfterId,
    int limit = kSplitRestorePageSize,
  }) async {
    panggilan.add(startAfterId);
    uidFetch.add(uid);
    final nomor = panggilan.length;
    await sebelumHalaman?.call(nomor);
    if (nomor == gagalPadaHalaman) {
      gagalPadaHalaman = -1;
      throw Exception('putus');
    }
    final mulai = startAfterId == null
        ? 0
        : docs.indexWhere((d) => d.id == startAfterId) + 1;
    return docs.sublist(mulai, (mulai + limit).clamp(0, docs.length));
  }
}

/// Local yang menaikkan epoch TEPAT saat dokumen tertentu diproses — meniru
/// baris pertama `clearAllLocalData()` yang berjalan SELAGI transaksi halaman
/// masih terbuka (sapuannya sendiri mengantre di belakang).
class _LocalBersela extends SplitLocalDatasourceImpl {
  _LocalBersela(this._db, this.pemicu) : super(_db);
  final AppDatabase _db;
  final String pemicu;
  @override
  Future<bool> hasPendingSyncFor(String collectionPath) async {
    if (collectionPath.endsWith('/$pemicu')) _db.sessionEpoch++;
    return super.hasPendingSyncFor(collectionPath);
  }
}

/// Stub halaman berurutan untuk perilaku SDK yang tak dimodelkan
/// fake_cloud_firestore: kompensasi latensi (halaman < 100 padahal dokumen
/// masih ada) dan kursor pending. Daftar habis = lemparan, jadi panggilan
/// berlebih terlihat sebagai `Left`, bukan loop tanpa akhir.
class _RemoteBerurutan implements SplitRemoteDatasource {
  _RemoteBerurutan(this.halaman);
  final List<List<SplitRemoteDoc>> halaman;
  final kursorPenuh = <String?>[];
  final kursorBertahap = <SplitRemoteDoc?>[];
  int gagalPadaHalaman = -1;

  List<SplitRemoteDoc> _ambil(int ke) {
    if (ke == gagalPadaHalaman) throw Exception('putus');
    if (ke > halaman.length) throw StateError('panggilan berlebih: ke-$ke');
    return halaman[ke - 1];
  }

  @override
  Future<List<SplitRemoteDoc>> fetchPage(
    String uid, {
    String? startAfterId,
    int limit = kSplitRestorePageSize,
  }) async {
    kursorPenuh.add(startAfterId);
    return _ambil(kursorPenuh.length);
  }

  @override
  Future<List<SplitRemoteDoc>> fetchChangedSince(
    String uid, {
    required int sinceMs,
    SplitRemoteDoc? after,
    int limit = kSplitRestorePageSize,
  }) async {
    kursorBertahap.add(after);
    return _ambil(kursorBertahap.length);
  }
}

/// Kait di titik-titik DALAM transaksi halaman, tanpa mengubah produksi.
class _LocalKait extends SplitLocalDatasourceImpl {
  _LocalKait(super.db, {this.padaCekAntrean, this.padaTulisMark});
  final void Function(String path)? padaCekAntrean;
  final void Function(int ms)? padaTulisMark;

  @override
  Future<bool> hasPendingSyncFor(String collectionPath) async {
    padaCekAntrean?.call(collectionPath);
    return super.hasPendingSyncFor(collectionPath);
  }

  @override
  Future<void> writeRestoreMark(int ms) async {
    await super.writeRestoreMark(ms);
    padaTulisMark?.call(ms);
  }
}

/// Merekam urutan pernyataan yang BENAR-BENAR dikirim ke SQLite, jadi "mark
/// ditulis di transaksi yang benar" terkunci tanpa seam di produksi.
class _Rekam extends QueryInterceptor {
  final log = <String>[];

  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    log.add('BEGIN');
    return super.beginTransaction(parent);
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) {
    log.add('COMMIT');
    return super.commitTransaction(inner);
  }

  @override
  Future<void> rollbackTransaction(TransactionExecutor inner) {
    log.add('ROLLBACK');
    return super.rollbackTransaction(inner);
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (statement.contains('"local_meta"')) log.add('MARK');
    if (statement.contains('"splits"')) log.add('SPLIT');
    return super.runInsert(executor, statement, args);
  }

  /// Deret berurutan yang sama diringkas: `SPLIT`×100 → satu `SPLIT`.
  List<String> get ringkas => [
    for (var i = 0; i < log.length; i++)
      if (i == 0 || log[i] != log[i - 1]) log[i],
  ];
}

/// Dokumen dengan `serverUpdatedAt` eksplisit (bukan deret naik `_dokumen`).
SplitRemoteDoc _doc(String id, int ts, {String title = 'Cloud'}) =>
    SplitRemoteDoc(
      id,
      splitRata(id: id, title: title).toFirestore(),
      serverUpdatedAt: Timestamp.fromMillisecondsSinceEpoch(ts),
    );

/// `serverUpdatedAt` dokumen ke-i = `tsAwal + i × 10` ms (V5).
List<SplitRemoteDoc> _dokumen(
  int n, {
  String awalan = 'r',
  int tsAwal = 1000,
}) => [
  for (var i = 0; i < n; i++)
    () {
      final id = '$awalan${i.toString().padLeft(3, '0')}';
      return SplitRemoteDoc(
        id,
        splitRata(id: id, title: 'Cloud').toFirestore(),
        serverUpdatedAt: Timestamp.fromMillisecondsSinceEpoch(tsAwal + i * 10),
      );
    }(),
];

/// `fetchPage` selalu ditolak server.
class _RemoteFirebase extends _Remote {
  _RemoteFirebase() : super(const []);
  @override
  Future<List<SplitRemoteDoc>> fetchPage(
    String uid, {
    String? startAfterId,
    int limit = kSplitRestorePageSize,
  }) async => throw FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
  );
}

/// #315 — tarik bertahap pertama ditahan di gerbang; semuanya berhalaman kosong.
class _RemoteTahanBertahap extends _Remote {
  _RemoteTahanBertahap() : super(const []);
  final gerbang = Completer<void>();
  @override
  Future<List<SplitRemoteDoc>> fetchChangedSince(
    String uid, {
    required int sinceMs,
    SplitRemoteDoc? after,
    int limit = kSplitRestorePageSize,
  }) async {
    panggilanBertahap.add(sinceMs);
    if (panggilanBertahap.length == 1) await gerbang.future;
    return const [];
  }
}

void main() {
  late AppDatabase db;
  late _Auth auth;
  late _Net net;
  late SessionGuard session;
  late SplitLedgerWriter writer;
  late int flush;
  late _User user;
  final catatan = <String>[];

  void pasangDb(AppDatabase baru) {
    db = baru;
    session = SessionGuard(db: db, auth: auth);
    writer = SplitLedgerWriter(
      db: db,
      session: session,
      clock: FixedClock(DateTime(2026, 9, 24, 19, 30)),
      requestFlush: () async => flush++,
    );
  }

  setUp(() {
    catatan.clear();
    auth = _Auth();
    user = _User();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    net = _Net();
    when(() => net.isConnected).thenAnswer((_) async => true);
    flush = 0;
    pasangDb(AppDatabase(NativeDatabase.memory()));
  });
  tearDown(() => db.close());

  SplitRepositoryImpl repo(
    SplitRemoteDatasource remote, {
    SplitLocalDatasource? local,
  }) => SplitRepositoryImpl(
    local: local ?? SplitLocalDatasourceImpl(db),
    remote: remote,
    writer: writer,
    network: net,
    session: session,
    recordError: (e, _) => catatan.add('$e'),
  );

  Future<List<Split>> semua() => db.select(db.splits).get();

  test(
    'T14.1 · insert-if-absent: lokal 1 baru + remote 5 lama → 6; lokal TAK ditimpa',
    () async {
      await db
          .into(db.splits)
          .insert(splitRata(id: 'r000', title: 'Lokal').toCompanion());
      await db
          .into(db.splits)
          .insert(splitRata(id: 'offline', title: 'Baru').toCompanion());
      final r = await repo(_Remote(_dokumen(5))).syncSplitsFromRemote();
      expect(r.getOrElse(() => -1), 4);
      expect(await semua(), hasLength(6));
      expect((await semua()).firstWhere((s) => s.id == 'r000').title, 'Lokal');
    },
  );

  for (final op in SyncOperation.values) {
    test(
      'T14.2 · id dengan operasi tertunda di antrean (${op.name}) DILEWATI',
      () async {
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                itemId: 'r001',
                collectionPath: 'users/u1/splits/r001',
                data: '{}',
                operation: op,
                createdAt: DateTime.now(),
              ),
            );
        await repo(_Remote(_dokumen(3))).syncSplitsFromRemote();
        expect((await semua()).map((s) => s.id).toSet(), {'r000', 'r002'});
      },
    );
  }

  test(
    'T14.3 · pencocokan antrean = collectionPath PERSIS, bukan itemId',
    () async {
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              itemId: 'r001',
              collectionPath: 'users/u1/goals/r001',
              data: '{}',
              operation: SyncOperation.delete,
              createdAt: DateTime.now(),
            ),
          );
      await repo(_Remote(_dokumen(3))).syncSplitsFromRemote();
      expect(await semua(), hasLength(3));
    },
  );

  test(
    'T14.4 · dokumen gagal codec → TETAP disisipkan, payloadState corrupt (E16)',
    () async {
      final docs = _dokumen(1);
      ((docs.single.data['payload'] as Map)['result'] as Map)['grandTotal'] = 1;
      await repo(_Remote(docs)).syncSplitsFromRemote();
      expect(
        SplitPayloadState.fromCode((await semua()).single.payloadState),
        SplitPayloadState.corrupt,
      );
    },
  );

  test(
    'T14.5 · kolom bertipe salah → dilewati; dokumen lain di halaman sama TETAP masuk (K5e)',
    () async {
      final docs = _dokumen(3);
      docs[1].data['dayKey'] = '20260924';
      await repo(_Remote(docs)).syncSplitsFromRemote();
      expect((await semua()).map((s) => s.id).toSet(), {'r000', 'r002'});
    },
  );

  test(
    'T14.6 · idempoten: dua kali → hasil sama, run kedua 0 tersisip',
    () async {
      final remote = _Remote(_dokumen(5));
      await repo(remote).syncSplitsFromRemote();
      expect(
        (await repo(remote).syncSplitsFromRemote()).getOrElse(() => -1),
        0,
      );
      expect(await semua(), hasLength(5));
    },
  );

  test(
    'T14.7 · paginasi 250 dokumen → 100/100/50 lalu halaman kosong, kursor = id terakhir',
    () async {
      final remote = _Remote(_dokumen(250));
      await repo(remote).syncSplitsFromRemote();
      expect(remote.panggilan, [null, 'r099', 'r199', 'r249']);
      expect(await semua(), hasLength(250));
    },
  );

  test(
    'T14.8 · putus setelah halaman 1 → halaman 1 tersimpan; run berikut melengkapi',
    () async {
      final remote = _Remote(_dokumen(250))..gagalPadaHalaman = 2;
      expect((await repo(remote).syncSplitsFromRemote()).isLeft(), isTrue);
      expect(await semua(), hasLength(100));
      await repo(remote).syncSplitsFromRemote();
      expect(await semua(), hasLength(250));
    },
  );

  test(
    'T14.9 · race deletedThisSession: snapshot memegang X, X dihapus + antrean terkirim → restore TAK menyisipkan X',
    () async {
      await db.into(db.splits).insert(splitRata(id: 'r001').toCompanion());
      await writer.delete(splitId: 'r001', alsoDeleteTx: false);
      await db
          .delete(db.syncQueue)
          .go(); // flush sudah mengirim delete — antrean kosong
      await repo(_Remote(_dokumen(3))).syncSplitsFromRemote();
      expect((await semua()).map((s) => s.id).toSet(), {'r000', 'r002'});
    },
  );

  test(
    'T14.10 · logout di antara halaman → halaman berikut ditolak, NOL baris akun lama',
    () async {
      final remote = _Remote(_dokumen(250))
        ..sebelumHalaman = (n) async {
          if (n == 2) await db.clearAllLocalData(); // uid mock TETAP u1
        };
      final r = await repo(remote).syncSplitsFromRemote();
      expect(r, const Left<Failure, int>(SessionChangedFailure()));
      expect(await semua(), isEmpty);
    },
  );

  test(
    'T14.11 · epoch naik SELAGI transaksi halaman terbuka → halaman itu di-rollback (cek di DALAM transaksi)',
    () async {
      final remote = _Remote(_dokumen(150));
      final r = await repo(
        remote,
        local: _LocalBersela(db, 'r120'),
      ).syncSplitsFromRemote();
      expect(r, const Left<Failure, int>(SessionChangedFailure()));
      expect(await semua(), hasLength(100)); // halaman 1 utuh, halaman 2 nol
    },
  );

  test(
    'T14.12 · restore TIDAK memanggil requestFlush & tetap jalan walau antrean berisi item macet (K5a)',
    () async {
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              itemId: 'g',
              collectionPath: 'users/u1/goals/g',
              data: '{}',
              operation: SyncOperation.create,
              createdAt: DateTime.now(),
            ),
          );
      await repo(_Remote(_dokumen(2))).syncSplitsFromRemote();
      expect(flush, 0);
      expect(await semua(), hasLength(2));
    },
  );

  test('T14.13 · dua pemanggilan bersamaan → satu run', () async {
    final remote = _Remote(_dokumen(2));
    final r = repo(remote);
    final a = r.syncSplitsFromRemote();
    final b = r.syncSplitsFromRemote();
    expect(identical(a, b), isTrue);
    await a;
    expect(remote.panggilan, [null, 'r001']);
  });

  group('V5 — watermark', () {
    Future<int?> mark() => SplitLocalDatasourceImpl(db).readRestoreMark();

    test(
      'T14.17 · tarik penuh TUNTAS → mark = serverUpdatedAt terbesar HALAMAN '
      'PERTAMA (keputusan C)',
      () async {
        await repo(_Remote(_dokumen(250))).syncSplitsFromRemote();
        expect(await mark(), 1000 + 99 * 10);
      },
    );

    test(
      'T14.18 · tarik penuh PUTUS di tengah → mark tetap null (halaman 1 tetap tersisip)',
      () async {
        final remote = _Remote(_dokumen(250))..gagalPadaHalaman = 2;
        await repo(remote).syncSplitsFromRemote();
        expect(await semua(), hasLength(100));
        expect(await mark(), isNull);
      },
    );

    test(
      'T14.19 · mark ada → HANYA tarik bertahap (fetchPage tak dipanggil); dokumen < mark tak dibaca',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(1500);
        final remote = _Remote(_dokumen(100)); // ts 1000..1990
        expect(
          (await repo(remote).syncSplitsFromRemote()).getOrElse(() => -1),
          50,
        ); // ts 1500..1990
        expect(remote.panggilan, isEmpty);
        expect(remote.panggilanBertahap, [1500]);
        expect(await mark(), 1990);
      },
    );

    test(
      'T14.20 · bertahap putus di halaman 2 → mark = maks halaman 1 (maju per halaman)',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(1000);
        final remote = _Remote(_dokumen(250))..gagalBertahapPadaHalaman = 2;
        expect((await repo(remote).syncSplitsFromRemote()).isLeft(), isTrue);
        expect(await semua(), hasLength(100));
        expect(await mark(), 1000 + 99 * 10);
        await repo(remote).syncSplitsFromRemote(); // melanjutkan dari mark
        expect(await semua(), hasLength(250));
        expect(await mark(), 1000 + 249 * 10);
      },
    );

    test(
      'T14.21 · mark tersapu clearAllLocalData → akun berikut kembali tarik penuh',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(9999);
        await db.clearAllLocalData();
        db.openSessionSeal(); // akun berikut sudah melewati bind
        final remote = _Remote(_dokumen(3));
        await repo(remote).syncSplitsFromRemote();
        expect(remote.panggilan, [null, 'r002']);
        expect(remote.panggilanBertahap, isEmpty);
      },
    );
  });

  Future<int?> markKini() => SplitLocalDatasourceImpl(db).readRestoreMark();
  Future<Set<String>> idSemua() async =>
      (await semua()).map((s) => s.id).toSet();

  group('Kewajiban 1 — M1: dokumen PELEMPAR sama dengan dokumen null', () {
    final racun = <String, void Function(Map<String, dynamic>)>{
      'payload NaN': (d) => (d['payload'] as Map)['racun'] = double.nan,
      'payload Infinity': (d) =>
          (d['payload'] as Map)['racun'] = double.infinity,
      'payload memuat Timestamp': (d) => (d['payload'] as Map)['racun'] =
          Timestamp.fromMillisecondsSinceEpoch(1),
      'payload memuat GeoPoint': (d) =>
          (d['payload'] as Map)['racun'] = const GeoPoint(1, 2),
      'createdAt di luar rentang DateTime': (d) =>
          d['createdAt'] = 8640000000000001,
      'updatedAt di luar rentang DateTime': (d) =>
          d['updatedAt'] = -8640000000000001,
    };

    racun.forEach((nama, pasang) {
      test('T14.22 · tarik penuh, $nama → tetangga tersisip, mark tertulis '
          '(termasuk ts dokumen pelempar)', () async {
        final docs = [
          _doc('r000', 1000),
          _doc('r001', 5000),
          _doc('r002', 2000),
        ];
        pasang(docs[1].data);
        expect(
          () => SplitModel.fromFirestore('r001', docs[1].data),
          throwsA(anything),
          reason: 'prasyarat: fixture ini memang melempar, bukan null',
        );
        final r = await repo(_Remote(docs)).syncSplitsFromRemote();
        expect(r, const Right<Failure, int>(2));
        expect(await idSemua(), {'r000', 'r002'});
        expect(await markKini(), 5000);
        expect(catatan, hasLength(1));
        expect(catatan.single, contains('r001'));
      });

      test(
        'T14.23 · tarik bertahap, $nama → tetangga tersisip, mark maju',
        () async {
          await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
          final docs = [
            _doc('r000', 1000),
            _doc('r001', 1500),
            _doc('r002', 2000),
          ];
          pasang(docs[1].data);
          final r = await repo(_Remote(docs)).syncSplitsFromRemote();
          expect(r, const Right<Failure, int>(2));
          expect(await idSemua(), {'r000', 'r002'});
          expect(await markKini(), 2000);
          expect(catatan, hasLength(1));
        },
      );
    });

    test('T14.24 · pelempar = dokumen TERAKHIR halaman: kursor tetap maju, '
        'halaman berikut tetap diambil (kedua mode)', () async {
      final penuh = _dokumen(150);
      penuh[99].data['createdAt'] = 8640000000000001;
      await repo(_Remote(penuh)).syncSplitsFromRemote();
      expect(await semua(), hasLength(149));
      expect((await idSemua()).contains('r099'), isFalse);
      expect(await markKini(), 1000 + 99 * 10);

      final bertahap = _dokumen(150, awalan: 's', tsAwal: 9000);
      bertahap[99].data['createdAt'] = 8640000000000001;
      final remote = _Remote(bertahap);
      await repo(remote).syncSplitsFromRemote();
      expect(await semua(), hasLength(149 + 149));
      expect(remote.kursorBertahap, hasLength(2));
    });

    test(
      'T14.25 · §7.2 catatan TANPA isi: null, pelempar, id kepanjangan',
      () async {
        final idPanjang = 'x' * 65;
        final nullKolom = _doc('r000', 1000, title: 'RAHASIA-JUDUL')
          ..data['dayKey'] = 'bukan-int';
        final pelempar = _doc('r001', 1001, title: 'RAHASIA-JUDUL')
          ..data['createdAt'] = 8640000000000001;
        final panjang = _doc(idPanjang, 1002, title: 'RAHASIA-JUDUL');
        await repo(
          _Remote([nullKolom, pelempar, panjang, _doc('r003', 1003)]),
        ).syncSplitsFromRemote();

        expect(await idSemua(), {'r003'});
        expect(catatan, hasLength(3));
        final semuaCatatan = catatan.join('\n');
        expect(semuaCatatan, isNot(contains('RAHASIA-JUDUL')));
        expect(semuaCatatan, isNot(contains('Raka')));
        expect(semuaCatatan, isNot(contains('8640000000000001')));
        expect(semuaCatatan, isNot(contains(idPanjang)));
        expect(catatan[0], contains('r000'));
        expect(catatan[1], contains('r001'));
        expect(catatan[2], contains('65'));
      },
    );
  });

  group('Kewajiban 2 — id > 64 karakter ditolak (rules §7.1)', () {
    final id64 = 'a' * 64;
    final id65 = 'b' * 65;

    test(
      'T14.26 · tarik penuh: 65 dilewati, tepat 64 tersisip, tetangga tetap',
      () async {
        final r = await repo(
          _Remote([
            _doc('r000', 1000),
            _doc(id64, 1001),
            _doc(id65, 1002),
            _doc('r003', 1003),
          ]),
        ).syncSplitsFromRemote();
        expect(r, const Right<Failure, int>(3));
        expect(await idSemua(), {'r000', id64, 'r003'});
        expect(await markKini(), 1003);
      },
    );

    test(
      'T14.27 · tarik bertahap: 65 dilewati, tepat 64 tersisip, mark tetap maju',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
        final r = await repo(
          _Remote([_doc('r000', 1000), _doc(id64, 1001), _doc(id65, 1002)]),
        ).syncSplitsFromRemote();
        expect(r, const Right<Failure, int>(2));
        expect(await idSemua(), {'r000', id64});
        expect(await markKini(), 1002);
      },
    );
  });

  group('Kewajiban 3 — kursor bertahap = halaman.last', () {
    test(
      'T14.28 · kursor halaman 2 = OBJEK dokumen terakhir, snapshot terbawa',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
        final fs = FakeFirebaseFirestore();
        final snapAsli = await fs.collection('x').doc('y').get();
        final docs = [
          for (final d in _dokumen(150))
            SplitRemoteDoc(
              d.id,
              d.data,
              serverUpdatedAt: d.serverUpdatedAt,
              snapshot: snapAsli,
            ),
        ];
        final remote = _Remote(docs);
        await repo(remote).syncSplitsFromRemote();
        expect(remote.kursorBertahap, hasLength(2));
        expect(remote.kursorBertahap.first, isNull);
        expect(identical(remote.kursorBertahap[1], docs[99]), isTrue);
        expect(remote.kursorBertahap[1]!.snapshot, isNotNull);
      },
    );

    test(
      'T14.29 · datasource asli di atas fake Firestore: penuh lalu bertahap',
      () async {
        final fs = FakeFirebaseFirestore();
        final kol = fs.collection('users').doc('u1').collection('splits');
        Future<void> tanam(List<SplitRemoteDoc> docs) async {
          for (final d in docs) {
            await kol.doc(d.id).set({
              ...d.data,
              'serverUpdatedAt': d.serverUpdatedAt,
            });
          }
        }

        await tanam(_dokumen(150));
        final r = repo(SplitRemoteDatasourceImpl(fs));
        expect(await r.syncSplitsFromRemote(), const Right<Failure, int>(150));
        expect(await markKini(), 1000 + 99 * 10);

        await tanam(_dokumen(130, awalan: 's', tsAwal: 5000));
        expect(await r.syncSplitsFromRemote(), const Right<Failure, int>(130));
        expect(await semua(), hasLength(280));
        expect(await markKini(), 5000 + 129 * 10);
      },
    );
  });

  group('Irisan empat penjaga — satu halaman, tetangga di sela-selanya', () {
    /// r001 antrean · r003 dihapus sesi ini (antrean sudah terkirim) ·
    /// r005 sudah ada lokal · r000/r002/r004/r006 tetangga yang WAJIB masuk.
    Future<void> antreDelete(String id) => db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            itemId: id,
            collectionPath: 'users/u1/splits/$id',
            data: '{}',
            operation: SyncOperation.delete,
            createdAt: DateTime.now(),
          ),
        );

    Future<void> hapusSesiIni(String id) async {
      await db.into(db.splits).insert(splitRata(id: id).toCompanion());
      await writer.delete(splitId: id, alsoDeleteTx: false);
      await (db.delete(
        db.syncQueue,
      )..where((q) => q.collectionPath.equals('users/u1/splits/$id'))).go();
    }

    Future<void> sudahLokal(String id) => db
        .into(db.splits)
        .insert(splitRata(id: id, title: 'Lokal').toCompanion());

    Future<List<SplitRemoteDoc>> siapkanIrisan() async {
      await antreDelete('r001');
      await hapusSesiIni('r003');
      await sudahLokal('r005');
      return _dokumen(7);
    }

    const tersisa = {'r000', 'r002', 'r004', 'r005', 'r006'};

    Future<void> cekHasilIrisan(Either<Failure, int> r) async {
      expect(r, const Right<Failure, int>(4));
      expect(await idSemua(), tersisa);
      final baris = {for (final s in await semua()) s.id: s.title};
      expect(baris['r005'], 'Lokal');
      for (final id in ['r000', 'r002', 'r004', 'r006']) {
        expect(baris[id], 'Cloud', reason: id);
      }
    }

    test('T14.30 · tarik penuh: keempat penjaga sekaligus, mark = maks halaman '
        'pertama', () async {
      final docs = await siapkanIrisan();
      await cekHasilIrisan(await repo(_Remote(docs)).syncSplitsFromRemote());
      expect(await markKini(), 1060);
    });

    test('T14.67 · Minor 5: penjaga 4b, 4c, 4d di halaman 1 DAN 2 tarik penuh '
        '(halaman tanpa mark), tetangga tetap masuk', () async {
      for (final id in ['r001', 'r101']) {
        await antreDelete(id);
      }
      for (final id in ['r003', 'r103']) {
        await hapusSesiIni(id);
      }
      for (final id in ['r005', 'r105']) {
        await sudahLokal(id);
      }
      final r = await repo(_Remote(_dokumen(150))).syncSplitsFromRemote();
      expect(r, const Right<Failure, int>(144));
      final ada = await idSemua();
      expect(ada, hasLength(146));
      expect(ada.intersection({'r001', 'r003', 'r101', 'r103'}), isEmpty);
      final judul = {for (final s in await semua()) s.id: s.title};
      expect(judul['r005'], 'Lokal');
      expect(judul['r105'], 'Lokal');
      expect(judul['r100'], 'Cloud');
      expect(await markKini(), 1000 + 99 * 10);
    });

    test('T14.31 · tarik bertahap: keempat penjaga sekaligus', () async {
      final docs = await siapkanIrisan();
      await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
      await cekHasilIrisan(await repo(_Remote(docs)).syncSplitsFromRemote());
      expect(await markKini(), 1060);
    });

    test('T14.32 · epoch berganti di dokumen TERAKHIR → SEMUA tetangga '
        'rollback, baris lokal r005 utuh, mark tak tertulis', () async {
      final docs = await siapkanIrisan();
      final local = _LocalKait(
        db,
        padaCekAntrean: (p) {
          if (p.endsWith('/r006')) db.sessionEpoch++;
        },
      );
      final r = await repo(_Remote(docs), local: local).syncSplitsFromRemote();
      expect(r, const Left<Failure, int>(SessionChangedFailure()));
      expect(await idSemua(), {'r005'});
      expect(await markKini(), isNull);
    });

    test('T14.33 · uid berganti di dokumen TERAKHIR, epoch tetap → rollback '
        '(cabang uid token, bukan cabang epoch)', () async {
      final docs = await siapkanIrisan();
      await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
      final epochAwal = db.sessionEpoch;
      final local = _LocalKait(
        db,
        padaCekAntrean: (p) {
          if (p.endsWith('/r006')) when(() => user.uid).thenReturn('u2');
        },
      );
      final r = await repo(_Remote(docs), local: local).syncSplitsFromRemote();
      expect(db.sessionEpoch, epochAwal);
      expect(r, const Left<Failure, int>(SessionChangedFailure()));
      expect(await idSemua(), {'r005'});
      expect(await markKini(), 500);
    });
  });

  group('V5 — mark hanya di transaksi yang benar', () {
    late _Rekam rekam;

    setUp(() async {
      await db.close();
      rekam = _Rekam();
      pasangDb(AppDatabase(NativeDatabase.memory().interceptWith(rekam)));
      await db.customSelect('SELECT 1').get(); // migrasi selesai sebelum rekam
      rekam.log.clear();
    });

    test('T14.34 · tarik penuh 250: MARK hanya di transaksi halaman KOSONG, '
        'sebelum COMMIT-nya', () async {
      await repo(_Remote(_dokumen(250))).syncSplitsFromRemote();
      expect(rekam.ringkas, [
        'BEGIN', 'SPLIT', 'COMMIT', //
        'BEGIN', 'SPLIT', 'COMMIT', //
        'BEGIN', 'SPLIT', 'COMMIT', //
        'BEGIN', 'MARK', 'COMMIT',
      ]);
    });

    test(
      'T14.35 · tarik bertahap 150: MARK di transaksi TIAP halaman',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
        rekam.log.clear();
        await repo(_Remote(_dokumen(150))).syncSplitsFromRemote();
        expect(rekam.ringkas, [
          'BEGIN', 'SPLIT', 'MARK', 'COMMIT', //
          'BEGIN', 'SPLIT', 'MARK', 'COMMIT',
        ]);
      },
    );

    test('T14.57 · bertahap tepat 100: halaman kedua kosong TIDAK membuka '
        'transaksi lagi', () async {
      await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
      rekam.log.clear();
      final remote = _Remote(_dokumen(100));
      await repo(remote).syncSplitsFromRemote();
      expect(remote.panggilanBertahap, hasLength(2));
      expect(rekam.ringkas, ['BEGIN', 'SPLIT', 'MARK', 'COMMIT']);
    });

    test('T14.62 · Minor 1: halaman 99 (delete in-flight) BUKAN tanda selesai: '
        'dokumen halaman berikut tersisip, MARK baru di transaksi halaman '
        'KOSONG', () async {
      final docs = _dokumen(150);
      final halaman1 = docs.sublist(0, 100)..removeAt(50); // 99 dokumen
      final remote = _RemoteBerurutan([halaman1, docs.sublist(100), const []]);

      expect(
        await repo(remote).syncSplitsFromRemote(),
        const Right<Failure, int>(149),
      );
      expect(remote.kursorPenuh, [null, 'r099', 'r149']);
      expect(await semua(), hasLength(149));
      expect((await idSemua()).containsAll(['r100', 'r149']), isTrue);
      expect(await markKini(), 1000 + 99 * 10);
      expect(rekam.ringkas, [
        'BEGIN', 'SPLIT', 'COMMIT', //
        'BEGIN', 'SPLIT', 'COMMIT', //
        'BEGIN', 'MARK', 'COMMIT',
      ]);
    });

    test('T14.63 · Minor 1: putus saat mengambil halaman kosong → mark tetap '
        'null, semua halaman berisi tetap tersimpan', () async {
      final docs = _dokumen(150);
      final remote = _RemoteBerurutan([
        docs.sublist(0, 100)..removeAt(50),
        docs.sublist(100),
        const [],
      ])..gagalPadaHalaman = 3;

      expect(
        await repo(remote).syncSplitsFromRemote(),
        const Left<Failure, int>(ServerFailure()),
      );
      expect(remote.kursorPenuh, [null, 'r099', 'r149']);
      expect(await semua(), hasLength(149));
      expect(await markKini(), isNull);
    });

    test('T14.64 · Minor 1: sesi berganti di transaksi halaman kosong → MARK '
        'di-rollback, halaman berisi yang sudah commit tetap', () async {
      final local = _LocalKait(db, padaTulisMark: (_) => db.sessionEpoch++);
      final remote = _RemoteBerurutan([_dokumen(3), const []]);

      expect(
        await repo(remote, local: local).syncSplitsFromRemote(),
        const Left<Failure, int>(SessionChangedFailure()),
      );
      expect(await semua(), hasLength(3));
      expect(await markKini(), isNull);
      expect(rekam.ringkas, [
        'BEGIN', 'SPLIT', 'COMMIT', //
        'BEGIN', 'MARK', 'ROLLBACK',
      ]);
    });

    test('T14.36 · rollback sesi di halaman berisi terakhir tarik penuh: mark '
        'tetap null, halaman 1 tetap ada', () async {
      final r = await repo(
        _Remote(_dokumen(150)),
        local: _LocalBersela(db, 'r120'),
      ).syncSplitsFromRemote();
      expect(r, const Left<Failure, int>(SessionChangedFailure()));
      expect(await markKini(), isNull);
      expect(await semua(), hasLength(100));
      expect(rekam.ringkas, [
        'BEGIN', 'SPLIT', 'COMMIT', //
        'BEGIN', 'SPLIT', 'ROLLBACK',
      ]);
    });

    test(
      'T14.37 · rollback sesi di halaman 2 bertahap: mark = maks halaman 1',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
        final r = await repo(
          _Remote(_dokumen(150)),
          local: _LocalBersela(db, 'r120'),
        ).syncSplitsFromRemote();
        expect(r, const Left<Failure, int>(SessionChangedFailure()));
        expect(await markKini(), 1000 + 99 * 10);
        expect(await semua(), hasLength(100));
      },
    );

    test(
      'T14.38 · rollback sesi di halaman 1 bertahap: mark tak bergerak',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
        final r = await repo(
          _Remote(_dokumen(50)),
          local: _LocalBersela(db, 'r020'),
        ).syncSplitsFromRemote();
        expect(r, const Left<Failure, int>(SessionChangedFailure()));
        expect(await markKini(), 500);
        expect(await semua(), isEmpty);
      },
    );

    // Tarik penuh: mark ada di transaksi halaman kosong, jadi 3 baris halaman
    // berisi sudah commit. Bertahap: mark sekonteks dengan sisipannya.
    for (final (mode, markAwal, barisTersisa) in [
      ('penuh', null, 3),
      ('bertahap', 500, 0),
    ]) {
      test('T14.39 · $mode: sesi berganti SESUDAH mark ditulis (ensureCurrent '
          'wajib terakhir) → transaksi mark rollback', () async {
        if (markAwal != null) {
          await SplitLocalDatasourceImpl(db).writeRestoreMark(markAwal);
        }
        final local = _LocalKait(db, padaTulisMark: (_) => db.sessionEpoch++);
        final r = await repo(
          _Remote(_dokumen(3)),
          local: local,
        ).syncSplitsFromRemote();
        expect(r, const Left<Failure, int>(SessionChangedFailure()));
        expect(await semua(), hasLength(barisTersisa));
        expect(await markKini(), markAwal);
      });

      test('T14.40 · $mode: tulis mark GAGAL → transaksi mark rollback, '
          'Left(ServerFailure)', () async {
        if (markAwal != null) {
          await SplitLocalDatasourceImpl(db).writeRestoreMark(markAwal);
        }
        final local = _LocalKait(
          db,
          padaTulisMark: (_) => throw StateError('tulis mark gagal'),
        );
        final r = await repo(
          _Remote(_dokumen(3)),
          local: local,
        ).syncSplitsFromRemote();
        expect(r, const Left<Failure, int>(ServerFailure()));
        expect(await semua(), hasLength(barisTersisa));
        expect(await markKini(), markAwal);
      });
    }
  });

  group('V5 — nilai mark', () {
    test('T14.41 · urutan id ≠ urutan waktu: maks di tengah halaman 1, halaman '
        'berikutnya lebih kecil → mark = maks halaman 1', () async {
      final docs = _dokumen(150);
      docs[5] = _doc('r005', 999999);
      await repo(_Remote(docs)).syncSplitsFromRemote();
      expect(await markKini(), 999999);
    });

    test(
      'T14.65 · Minor 2: halaman.last bertahap tertunda (tanpa ts) → berhenti '
      'tanpa memajukan kursor; halaman diproses, mark dari yang ber-ts',
      () async {
        await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
        final tertunda = SplitRemoteDoc(
          'r099',
          splitRata(id: 'r099').toFirestore(),
        );
        final remote = _RemoteBerurutan([
          [..._dokumen(99), tertunda],
        ]);

        expect(
          await repo(remote).syncSplitsFromRemote(),
          const Right<Failure, int>(100),
        );
        expect(remote.kursorBertahap, [null]);
        expect(await semua(), hasLength(100));
        expect(await markKini(), 1000 + 98 * 10);
      },
    );

    test('T14.66 · Minor 2: seluruh halaman bertahap tertunda → berhenti, mark '
        'tak bergerak', () async {
      await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
      final remote = _RemoteBerurutan([
        [for (final d in _dokumen(100)) SplitRemoteDoc(d.id, d.data)],
      ]);

      expect(
        await repo(remote).syncSplitsFromRemote(),
        const Right<Failure, int>(100),
      );
      expect(remote.kursorBertahap, [null]);
      expect(await markKini(), 500);
    });

    test('T14.58 · C: X (di belakang kursor) dan Y (di depan kursor) ditulis '
        'perangkat lain selama paginasi → run kedua MENGAMBIL X', () async {
      final docs = _dokumen(150);
      final remote = _Remote(docs)
        ..sebelumHalaman = (n) async {
          if (n == 2) {
            docs.insert(0, _doc('a000', 3000)); // X
            docs.add(_doc('z999', 4000)); // Y
          }
        };
      final r = repo(remote);

      expect(await r.syncSplitsFromRemote(), const Right<Failure, int>(151));
      expect((await idSemua()).contains('a000'), isFalse);
      expect((await idSemua()).contains('z999'), isTrue);
      expect(await markKini(), 1000 + 99 * 10);

      expect(await r.syncSplitsFromRemote(), const Right<Failure, int>(1));
      expect(remote.panggilanBertahap, [1000 + 99 * 10]);
      expect((await idSemua()).contains('a000'), isTrue);
      expect(await semua(), hasLength(152));
      expect(await markKini(), 4000);
    });

    test('T14.59 · C: tiga halaman, ts terbesar halaman 1 di TENGAH, halaman '
        'berikutnya lebih besar → mark = maks halaman 1 persis', () async {
      final docs = _dokumen(250); // ujung halaman 1 = 1990, halaman 3 s.d. 3490
      docs[50] = _doc('r050', 2000);
      await repo(_Remote(docs)).syncSplitsFromRemote();
      expect(await semua(), hasLength(250));
      expect(await markKini(), 2000);
    });

    test(
      'T14.60 · C: halaman 1 tanpa ts, halaman 2 punya ts → mark NULL (tak '
      'jatuh ke maks halaman berikutnya); run berikut tarik penuh lagi',
      () async {
        final tanpaTs = [
          for (var i = 0; i < 100; i++)
            () {
              final id = 'a${i.toString().padLeft(3, '0')}';
              return SplitRemoteDoc(id, splitRata(id: id).toFirestore());
            }(),
        ];
        final remote = _Remote([...tanpaTs, ..._dokumen(50)]);
        final r = repo(remote);

        expect(await r.syncSplitsFromRemote(), const Right<Failure, int>(150));
        expect(remote.panggilan, [null, 'a099', 'r049']);
        expect(await markKini(), isNull);

        expect(await r.syncSplitsFromRemote(), const Right<Failure, int>(0));
        expect(remote.panggilan, [null, 'a099', 'r049', null, 'a099', 'r049']);
        expect(remote.panggilanBertahap, isEmpty);
        expect(await markKini(), isNull);
      },
    );

    for (final (halamanPutus, barisTersimpan) in [
      (2, 100),
      (3, 200),
      (4, 250), // halaman kosong penanda tuntas
    ]) {
      test(
        'T14.61 · C: putus di halaman $halamanPutus dari 4 → mark tetap null '
        'walau maks halaman 1 sudah diketahui; run berikut menulis mark',
        () async {
          final remote = _Remote(_dokumen(250))
            ..gagalPadaHalaman = halamanPutus;
          final r = repo(remote);

          expect(
            await r.syncSplitsFromRemote(),
            const Left<Failure, int>(ServerFailure()),
          );
          expect(await markKini(), isNull);
          expect(await semua(), hasLength(barisTersimpan));

          await r.syncSplitsFromRemote();
          expect(await semua(), hasLength(250));
          expect(await markKini(), 1000 + 99 * 10);
          expect(remote.panggilanBertahap, isEmpty);
        },
      );
    }

    test(
      'T14.42 · tepat 100 dokumen: halaman kedua kosong tetap menulis mark',
      () async {
        final remote = _Remote(_dokumen(100));
        expect(
          await repo(remote).syncSplitsFromRemote(),
          const Right<Failure, int>(100),
        );
        expect(remote.panggilan, [null, 'r099']);
        expect(await markKini(), 1990);
      },
    );

    test('T14.43 · tepat 100 dokumen, sesi berganti sebelum halaman kosong → '
        'mark tetap null, halaman 1 tetap', () async {
      final remote = _Remote(_dokumen(100))
        ..sebelumHalaman = (n) async {
          if (n == 2) db.sessionEpoch++;
        };
      expect(
        await repo(remote).syncSplitsFromRemote(),
        const Left<Failure, int>(SessionChangedFailure()),
      );
      expect(await markKini(), isNull);
      expect(await semua(), hasLength(100));
    });

    test('T14.44 · dokumen tanpa serverUpdatedAt tetap masuk; mark dari yang '
        'punya saja; semua null → mark tetap null', () async {
      final tanpaTs = SplitRemoteDoc(
        'n000',
        splitRata(id: 'n000').toFirestore(),
      );
      await repo(_Remote([tanpaTs])).syncSplitsFromRemote();
      expect(await idSemua(), {'n000'});
      expect(await markKini(), isNull);

      final campur = SplitRemoteDoc(
        'n001',
        splitRata(id: 'n001').toFirestore(),
      );
      await repo(_Remote([_doc('m000', 1234), campur])).syncSplitsFromRemote();
      expect(await idSemua(), {'n000', 'n001', 'm000'});
      expect(await markKini(), 1234);
    });

    test(
      'T14.45 · koleksi kosong: tarik penuh Right(0), mark null, satu fetch; '
      'bertahap kosong: mark tak bergerak',
      () async {
        final remote = _Remote(const []);
        expect(
          await repo(remote).syncSplitsFromRemote(),
          const Right<Failure, int>(0),
        );
        expect(remote.panggilan, [null]);
        expect(await markKini(), isNull);

        await SplitLocalDatasourceImpl(db).writeRestoreMark(777);
        expect(
          await repo(remote).syncSplitsFromRemote(),
          const Right<Failure, int>(0),
        );
        expect(remote.panggilanBertahap, [777]);
        expect(await markKini(), 777);
      },
    );
  });

  group('Failure tepat & §7.2 pada galat umum', () {
    test('T14.46 · galat jaringan di tengah → PERSIS Left(ServerFailure) '
        '(kedua mode), bukan Future gagal', () async {
      final penuh = _Remote(_dokumen(150))..gagalPadaHalaman = 2;
      expect(
        await repo(penuh).syncSplitsFromRemote(),
        const Left<Failure, int>(ServerFailure()),
      );
      await SplitLocalDatasourceImpl(db).writeRestoreMark(500);
      final bertahap = _Remote(_dokumen(150))..gagalBertahapPadaHalaman = 2;
      expect(
        await repo(bertahap).syncSplitsFromRemote(),
        const Left<Failure, int>(ServerFailure()),
      );
    });

    test('T14.47 · §7.2 SqliteException asli (memuat parameters: judul & nama '
        'teman) TAK masuk catatan', () async {
      await db.customStatement(
        'CREATE TRIGGER penuh BEFORE INSERT ON splits '
        "BEGIN SELECT RAISE(ABORT, 'disk penuh'); END",
      );
      final r = await repo(
        _Remote([_doc('r000', 1000, title: 'RAHASIA-JUDUL')]),
      ).syncSplitsFromRemote();
      expect(r, const Left<Failure, int>(ServerFailure()));
      expect(catatan, hasLength(1));
      expect(catatan.single, contains('SqliteException'));
      expect(catatan.single, isNot(contains('RAHASIA-JUDUL')));
      expect(catatan.single, isNot(contains('Raka')));
    });

    test(
      'T14.48 · FirebaseException diteruskan utuh (kode untuk diagnosa)',
      () async {
        final remote = _RemoteFirebase();
        final r = await repo(remote).syncSplitsFromRemote();
        expect(r, const Left<Failure, int>(ServerFailure()));
        expect(catatan.single, contains('permission-denied'));
      },
    );
  });

  group('Restore lewat batas waktu bootstrap (timeout bukan pembatalan)', () {
    test('T14.49 · run akun lama masih hidup, logout, akun baru login → akun '
        'baru dapat run SENDIRI; run lama ditolak sesi', () async {
      final gerbang = Completer<void>();
      final remote = _Remote(_dokumen(2))
        ..sebelumHalaman = (n) async {
          if (n == 1) await gerbang.future;
        };
      final r = repo(remote);
      final lama = r.syncSplitsFromRemote(); // u1, tertahan di fetchPage
      await pumpEventQueue();
      await db.clearAllLocalData();
      db.openSessionSeal(); // akun berikut sudah melewati bind
      when(() => user.uid).thenReturn('u2');

      final baru = r.syncSplitsFromRemote();
      expect(identical(lama, baru), isFalse);
      expect(await baru, const Right<Failure, int>(2));
      expect(remote.uidFetch, ['u1', 'u2', 'u2']);
      expect(await semua(), hasLength(2));
      final markBaru = await markKini();

      gerbang.complete();
      expect(await lama, const Left<Failure, int>(SessionChangedFailure()));
      expect(await semua(), hasLength(2));
      expect(await markKini(), markBaru);
    });

    test('T14.68 · Minor 3: uid berganti, epoch TETAP (akun tercabut tanpa '
        'sapuan) → akun baru tetap dapat run SENDIRI', () async {
      final gerbang = Completer<void>();
      final remote = _Remote(_dokumen(2))
        ..sebelumHalaman = (n) async {
          if (n == 1) await gerbang.future;
        };
      final r = repo(remote);
      final lama = r.syncSplitsFromRemote();
      await pumpEventQueue();
      final epochAwal = db.sessionEpoch;
      when(() => user.uid).thenReturn('u2');

      final baru = r.syncSplitsFromRemote();
      expect(identical(lama, baru), isFalse);
      expect(await baru, const Right<Failure, int>(2));
      expect(db.sessionEpoch, epochAwal);
      expect(remote.uidFetch, ['u1', 'u2', 'u2']);

      gerbang.complete();
      expect(await lama, const Left<Failure, int>(SessionChangedFailure()));
      expect(await semua(), hasLength(2));
    });

    test(
      'T14.50 · uid SAMA login ulang (epoch naik) → tetap run baru',
      () async {
        final gerbang = Completer<void>();
        final remote = _Remote(_dokumen(2))
          ..sebelumHalaman = (n) async {
            if (n == 1) await gerbang.future;
          };
        final r = repo(remote);
        final lama = r.syncSplitsFromRemote();
        await pumpEventQueue();
        await db.clearAllLocalData();
        db.openSessionSeal(); // login ulang sudah melewati bind

        expect(await r.syncSplitsFromRemote(), const Right<Failure, int>(2));
        expect(await semua(), hasLength(2));
        gerbang.complete();
        await lama;
      },
    );

    test(
      'T14.51 · run lama selesai belakangan TAK mengosongkan slot run baru',
      () async {
        final gerbangLama = Completer<void>();
        final gerbangBaru = Completer<void>();
        final remote = _Remote(_dokumen(2))
          ..sebelumHalaman = (n) async {
            if (n == 1) await gerbangLama.future;
            if (n == 2) await gerbangBaru.future;
          };
        final r = repo(remote);
        final lama = r.syncSplitsFromRemote();
        await pumpEventQueue();
        db.sessionEpoch++;
        final baru = r.syncSplitsFromRemote();
        await pumpEventQueue();

        gerbangLama.complete();
        await lama;
        await pumpEventQueue();
        expect(identical(r.syncSplitsFromRemote(), baru), isTrue);

        gerbangBaru.complete();
        await baru;
      },
    );

    test('T14.52 · capture() melempar → Left, bukan lemparan sinkron yang '
        'memutus daftar Future.wait koordinator', () async {
      when(() => auth.currentUser).thenThrow(StateError('auth belum siap'));
      final r = repo(_Remote(_dokumen(2)));
      late Future<Either<Failure, int>> f;
      expect(() => f = r.syncSplitsFromRemote(), returnsNormally);
      expect(await f, const Left<Failure, int>(ServerFailure()));
      expect(catatan, hasLength(1));
      expect(catatan.single, contains('StateError'));
      expect(catatan.single, isNot(contains('auth belum siap')));
    });
  });

  test('T14.14 · offline / belum login → Right(0) tanpa fetch', () async {
    final remote = _Remote(_dokumen(2));
    when(() => net.isConnected).thenAnswer((_) async => false);
    expect((await repo(remote).syncSplitsFromRemote()).getOrElse(() => -1), 0);
    when(() => net.isConnected).thenAnswer((_) async => true);
    when(() => auth.currentUser).thenReturn(null);
    expect((await repo(remote).syncSplitsFromRemote()).getOrElse(() => -1), 0);
    expect(remote.panggilan, isEmpty);
  });

  group('#315 — ensureSplitsRestored: dicoba lagi saat Riwayat dibuka', () {
    int jumlahPanggilan(_Remote r) =>
        r.panggilan.length + r.panggilanBertahap.length;

    test('R1 · gagal → false; panggilan berikut menarik lagi → true', () async {
      final remote = _Remote(_dokumen(2))..gagalPadaHalaman = 1;
      final r = repo(remote);
      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(false));
      expect(await semua(), isEmpty);

      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(true));
      expect(await semua(), hasLength(2));
    });

    test(
      'R2 · bootstrap sudah sukses di sesi ini → true TANPA jaringan',
      () async {
        final remote = _Remote(_dokumen(2));
        final r = repo(remote);
        await r.syncSplitsFromRemote();
        final n = jumlahPanggilan(remote);

        expect(
          await r.ensureSplitsRestored(),
          const Right<Failure, bool>(true),
        );
        expect(jumlahPanggilan(remote), n);
      },
    );

    test('R3 · offline (Right(0)) TIDAK dihitung sukses', () async {
      final remote = _Remote(_dokumen(2));
      final r = repo(remote);
      when(() => net.isConnected).thenAnswer((_) async => false);
      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(false));
      expect(remote.panggilan, isEmpty);

      when(() => net.isConnected).thenAnswer((_) async => true);
      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(true));
      expect(await semua(), hasLength(2));
    });

    test('R4 · belum login → false tanpa fetch', () async {
      final remote = _Remote(_dokumen(2));
      when(() => auth.currentUser).thenReturn(null);
      expect(
        await repo(remote).ensureSplitsRestored(),
        const Right<Failure, bool>(false),
      );
      expect(remote.panggilan, isEmpty);
    });

    test(
      'R5 · tanpa retry otomatis: satu panggilan = paling banyak satu run',
      () async {
        final remote = _Remote(_dokumen(2))..gagalPadaHalaman = 1;
        await repo(remote).ensureSplitsRestored();
        expect(remote.panggilan, hasLength(1));
      },
    );

    test(
      'R6 · run bootstrap masih berjalan → digabung, bukan tarikan kedua',
      () async {
        final gerbang = Completer<void>();
        final remote = _Remote(_dokumen(2))
          ..sebelumHalaman = (n) async {
            if (n == 1) await gerbang.future;
          };
        final r = repo(remote);
        final bootstrap = r.syncSplitsFromRemote();
        await pumpEventQueue();
        final riwayat = r.ensureSplitsRestored();
        await pumpEventQueue();
        expect(remote.panggilan, hasLength(1));

        gerbang.complete();
        expect(await riwayat, const Right<Failure, bool>(true));
        await bootstrap;
        expect(remote.panggilan, [null, 'r001']);
      },
    );

    test('R7 · ganti akun → sukses akun lama tak berlaku', () async {
      final remote = _Remote(_dokumen(2));
      final r = repo(remote);
      await r.ensureSplitsRestored();
      await db.clearAllLocalData();
      db.openSessionSeal();
      when(() => user.uid).thenReturn('u2');

      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(true));
      expect(remote.uidFetch.last, 'u2');
      expect(await semua(), hasLength(2));
    });

    test('R8 · run akun lama (halaman kosong) selesai belakangan TAK menimpa '
        'penanda akun baru', () async {
      await SplitLocalDatasourceImpl(db).writeRestoreMark(1000);
      final remote = _RemoteTahanBertahap();
      final r = repo(remote);
      final lama = r.syncSplitsFromRemote();
      await pumpEventQueue();
      when(() => user.uid).thenReturn('u2');
      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(true));

      remote.gerbang.complete();
      await lama;
      final n = remote.panggilanBertahap.length;
      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(true));
      expect(remote.panggilanBertahap, hasLength(n));
    });

    test('R9 · split yang dihapus di sela percobaan tak hidup lagi', () async {
      // Halaman 1 masuk, halaman kosong penutup gagal → belum sukses.
      final remote = _Remote(_dokumen(2))..gagalPadaHalaman = 2;
      final r = repo(remote);
      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(false));
      expect(await semua(), hasLength(2));
      await writer.delete(splitId: 'r000', alsoDeleteTx: false);
      // Antrean sudah terkirim: tinggal penjaga deletedThisSession.
      await db.delete(db.syncQueue).go();

      expect(await r.ensureSplitsRestored(), const Right<Failure, bool>(true));
      expect((await semua()).map((s) => s.id), ['r001']);
    });
  });
}
