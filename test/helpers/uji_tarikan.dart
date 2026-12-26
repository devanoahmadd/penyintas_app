import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';

import 'antrean.dart';
import 'firestore_doc_mock.dart';
import 'penulis.dart';

class JaringanTiruan extends Mock implements NetworkInfo {}

/// Yang membedakan tarikan kategori dan limit. Isi dokumen diwakili satu
/// angka [nilai]: nominal untuk limit, `'Nama $nilai'` untuk kategori.
abstract class JenisTarikan {
  String get koleksi;
  Future<Either<Failure, int>> Function() bangun(AlatTarikan a);
  Map<String, dynamic> dokumen(int nilai);

  /// Hanya field yang wajib.
  Map<String, dynamic> dokumenInti(int nilai);
  Future<void> tanam(AppDatabase db, String slug, int nilai);

  /// slug → nilai; kategori bawaan tidak ikut.
  Future<Map<String, int>> isi(AppDatabase db);
  Future<void> periksaNilaiBawaan(AppDatabase db, String slug);
}

/// Drift, `SessionGuard`, `PullGuards`, dan datasource ASLI; hanya jawaban
/// `CollectionReference`-nya yang ditiru, supaya `parseDocs` ikut teruji.
class AlatTarikan {
  AlatTarikan(this.jenis) {
    when(() => network.isConnected).thenAnswer((_) async => true);
    server({});
    tarik = jenis.bangun(this);
  }

  final JenisTarikan jenis;
  final db = AppDatabase(NativeDatabase.memory());
  final auth = authDengan('u1');
  final network = JaringanTiruan();
  final _fs = MockKoleksiFirestore();
  final dicatat = <Object>[];
  int jumlahBaca = 0;

  late final session = SessionGuard(db: db, auth: auth);
  late final sent = SentPaths(sessionEpoch: () => db.sessionEpoch);
  late final guards = PullGuards(db: db, sent: sent);
  late final Future<Either<Failure, int>> Function() tarik;

  FirebaseFirestore get firestore => _fs.firestore;
  void catat(Object e, StackTrace _) => dicatat.add(e);
  String path(String slug) => 'users/u1/${jenis.koleksi}/$slug';
  Future<Map<String, int>> isi() => jenis.isi(db);

  void _jawab(Future<QuerySnapshot<Map<String, dynamic>>> Function() jawaban) =>
      when(() => _fs.koleksi.get(any())).thenAnswer((_) {
        jumlahBaca++;
        return jawaban();
      });

  void serverMentah(Map<String, Map<String, dynamic>> docs) =>
      _jawab(() async => kumpulanDokumen(docs));

  void server(Map<String, int> nilai) => serverMentah({
    for (final e in nilai.entries) e.key: jenis.dokumen(e.value),
  });

  /// Panggil hasilnya untuk memberi jawaban.
  void Function(Map<String, int>) serverMenggantung() {
    final c = Completer<QuerySnapshot<Map<String, dynamic>>>();
    _jawab(() => c.future);
    return (nilai) => c.complete(
      kumpulanDokumen({
        for (final e in nilai.entries) e.key: jenis.dokumen(e.value),
      }),
    );
  }

  void serverGagal(Object e) => _jawab(() async => throw e);
}

void ujiTarikan(JenisTarikan jenis) {
  late AlatTarikan a;
  setUp(() => a = AlatTarikan(jenis));
  tearDown(() => a.db.close());

  Failure? gagal(Either<Failure, int> e) => e.fold((f) => f, (_) => null);

  test('yang belum ada ditambahkan; yang sudah ada tidak ditimpa', () async {
    await jenis.tanam(a.db, 'kursus', 1);
    a.server({'kursus': 2, 'hobi': 3});
    expect(await a.tarik(), const Right<Failure, int>(1));
    expect(await a.isi(), {'kursus': 1, 'hobi': 3});
  });

  test('dihapus offline, delete masih antre → tidak muncul lagi', () async {
    await sisipAntrean(a.db, a.path('kursus'), SyncOperation.delete);
    a.server({'kursus': 1, 'hobi': 2});
    expect(await a.tarik(), const Right<Failure, int>(1));
    expect((await a.isi()).keys, ['hobi']);
  });

  test('delete terkirim selagi server menjawab → tidak muncul lagi', () async {
    final jawab = a.serverMenggantung();
    final f = a.tarik();
    await pumpEventQueue();
    a.sent.record(a.path('kursus'));
    jawab({'kursus': 1});
    expect(await f, const Right<Failure, int>(0));
    expect(await a.isi(), isEmpty);
  });

  test('satu dokumen rusak → sisanya masuk', () async {
    a.serverMentah({
      'rusak': {'type': 'x', 'limitAmount': 'x'},
      'hobi': jenis.dokumen(2),
    });
    expect(await a.tarik(), const Right<Failure, int>(1));
    expect(await a.isi(), {'hobi': 2});
  });

  test('field pelengkap hilang → nilai bawaan', () async {
    a.serverMentah({'hobi': jenis.dokumenInti(2)});
    expect(await a.tarik(), const Right<Failure, int>(1));
    expect(await a.isi(), {'hobi': 2});
    await jenis.periksaNilaiBawaan(a.db, 'hobi');
  });

  test('ID dokumen yang menang, bukan slug di dalam isinya', () async {
    a.serverMentah({
      'hobi': {...jenis.dokumen(2), 'slug': 'lain', 'category': 'lain'},
    });
    await a.tarik();
    expect((await a.isi()).keys, ['hobi']);
  });

  test('offline → NetworkFailure, server tidak dipanggil', () async {
    when(() => a.network.isConnected).thenAnswer((_) async => false);
    expect(gagal(await a.tarik()), isA<NetworkFailure>());
    expect(a.jumlahBaca, 0);
  });

  test('server lewat 30 detik → Left; jawaban terlambat tidak menulis', () {
    fakeAsync((async) {
      final b = AlatTarikan(jenis);
      final jawab = b.serverMenggantung();
      Either<Failure, int>? hasil;
      b.tarik().then((h) => hasil = h);
      async.elapse(const Duration(seconds: 29));
      expect([b.jumlahBaca, hasil], [1, null]);
      async.elapse(const Duration(seconds: 2));
      expect(gagal(hasil!), isA<ServerFailure>());
      jawab({'kursus': 1});
      async.elapse(const Duration(seconds: 1));
      Map<String, int>? isi;
      b.isi().then((i) => isi = i);
      async.elapse(const Duration(seconds: 1));
      expect(isi, isEmpty);
      b.db.close();
      async.elapse(const Duration(seconds: 1));
    });
  });

  test('server gagal → Left, tabel utuh', () async {
    await jenis.tanam(a.db, 'kursus', 1);
    a.serverGagal(
      FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
    );
    expect(gagal(await a.tarik()), isA<ServerFailure>());
    expect(await a.isi(), {'kursus': 1});
  });

  test('galat dicatat tanpa isi, sekali per jenis per sesi', () async {
    a.serverGagal(const FormatException('RAHASIA'));
    await a.tarik();
    await a.tarik();
    expect(a.dicatat, hasLength(1));
    expect('${a.dicatat.single}', isNot(contains('RAHASIA')));
    a.serverGagal(StateError('RAHASIA'));
    await a.tarik();
    expect(a.dicatat, hasLength(2));
    a.db.sessionEpoch++;
    await a.tarik();
    expect(a.dicatat, hasLength(3));
  });

  test('jawaban tiba sesudah sapuan logout → tabel kosong', () async {
    final jawab = a.serverMenggantung();
    final f = a.tarik();
    await pumpEventQueue();
    await a.db.clearAllLocalData();
    jawab({'kursus': 1});
    expect(gagal(await f), isA<SessionChangedFailure>());
    expect(await a.isi(), isEmpty);
  });
}
