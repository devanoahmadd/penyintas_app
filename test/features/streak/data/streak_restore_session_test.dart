import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/streak/data/datasources/streak_local_datasource.dart';
import 'package:penyintas_app/features/streak/data/datasources/streak_mark_remote_datasource.dart';
import 'package:penyintas_app/features/streak/data/models/streak_mark_model.dart';
import 'package:penyintas_app/features/streak/data/repositories/streak_repository_impl.dart';

import '../../../helpers/antrean.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Network extends Mock implements NetworkInfo {}

class _Remote extends Mock implements StreakMarkRemoteDatasource {}

class _FakeMark extends Fake implements StreakMarkModel {}

void main() {
  setUpAll(() => registerFallbackValue(_FakeMark()));

  late AppDatabase db;
  late SessionGuard sesi;
  late StreakLocalDatasourceImpl local;
  late _Remote remote;
  late StreakRepositoryImpl repo;

  StreakMarkModel mark(int hari) => StreakMarkModel(
    dayKey: hari,
    markedAt: DateTime.utc(2026, 9, 3),
    timezone: 'WIB',
  );
  Future<void> tandaiLokal(int hari) => local.insertMark(
    dayKey: hari,
    markedAt: DateTime.utc(2026, 9, 3),
    timezone: 'WIB',
    viaClockCorrection: false,
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    local = StreakLocalDatasourceImpl(db);
    remote = _Remote();
    final auth = _Auth();
    final user = _User();
    final network = _Network();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    sesi = SessionGuard(db: db, auth: auth);
    when(() => network.isConnected).thenAnswer((_) async => true);
    repo = StreakRepositoryImpl(
      requestFlush: () async {},
      local: local,
      remote: remote,
      network: network,
      clock: FixedClock(DateTime(2026, 9, 5, 10)),
      epochDay: 20260901,
      session: sesi,
    );
  });
  tearDown(() async {
    repo.dispose();
    await db.close();
  });

  test('jawaban server tiba sesudah sapuan → tabel tetap kosong', () async {
    final jawaban = Completer<List<StreakMarkModel>>();
    when(
      () => remote.getMarks(sinceDayKey: any(named: 'sinceDayKey')),
    ).thenAnswer((_) => jawaban.future);

    final f = repo.syncMarksFromRemote();
    await pumpEventQueue();
    await db.clearAllLocalData();
    jawaban.complete([mark(20260903)]);

    final hasil = await f;
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    expect(await db.select(db.streakDayMarks).get(), isEmpty);
  });

  test('sesi berganti → tulis DAN hapus dibatalkan bersama', () async {
    await tandaiLokal(20260902);
    await local.markSynced(
      20260902,
      markedAt: (await local.findMark(20260902))!.markedAt,
    ); // absen dari tarikan → calon dihapus

    await expectLater(
      local.applyRemoteMarks(
        [mark(20260903)],
        uid: 'u1',
        before: await local.snapshotForPull('u1'),
        sinceDayKey: 20260901,
        ensureCurrent: () => throw const SessionChangedException(),
      ),
      throwsA(isA<SessionChangedException>()),
    );
    final sisa = await db.select(db.streakDayMarks).get();
    expect(sisa.map((r) => r.dayKey), [20260902]);
  });

  test('sesi berganti sesudah penulisan dimulai → tetap ditolak', () async {
    // Cek sekali di luar transaksi akan lolos di sini (TOCTOU, lih. T10.18).
    final token = sesi.capture()!;
    final f = local.applyRemoteMarks(
      [mark(20260903)],
      uid: 'u1',
      before: await local.snapshotForPull('u1'),
      sinceDayKey: 20260901,
      ensureCurrent: () => sesi.ensureCurrent(token),
    );
    db.sessionEpoch++;
    await expectLater(f, throwsA(isA<SessionChangedException>()));
    expect(await db.select(db.streakDayMarks).get(), isEmpty);
  });

  test('sesi tersegel → tidak menarik', () async {
    await db.clearAllLocalData();
    final hasil = await repo.syncMarksFromRemote();
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    verifyNever(() => remote.getMarks(sinceDayKey: any(named: 'sinceDayKey')));
  });

  test('dorongan berhenti saat sesi berganti di antara dua kiriman', () async {
    await tandaiLokal(20260902);
    await tandaiLokal(20260903);
    when(() => remote.saveMark(any())).thenAnswer((_) async {
      db.sessionEpoch++; // sapuan akun lama menang selagi kiriman di udara
    });

    await repo.pushPendingMarks();

    verify(() => remote.saveMark(any())).called(1);
    final baris = await db.select(db.streakDayMarks).get();
    expect(baris.where((r) => r.isSynced), isEmpty);
  });

  test(
    'sapuan selagi kiriman di udara → tidak ada delete yang diantrekan',
    () async {
      // Baris yang hilang karena SAPUAN bukan undo: menghapus dokumennya di
      // cloud berarti menghilangkan penanda akun yang baru logout.
      await tandaiLokal(20260902);
      when(
        () => remote.saveMark(any()),
      ).thenAnswer((_) async => db.clearAllLocalData());

      await repo.pushPendingMarks();

      expect(await db.select(db.syncQueue).get(), isEmpty);
    },
  );

  Future<List<int>> hari() async =>
      (await db.select(db.streakDayMarks).get()).map((r) => r.dayKey).toList();
  Future<void> semuaTerkirim() => db
      .update(db.streakDayMarks)
      .write(const StreakDayMarksCompanion(isSynced: Value(true)));
  void jawab(Completer<List<StreakMarkModel>> c) => when(
    () => remote.getMarks(sinceDayKey: any(named: 'sinceDayKey')),
  ).thenAnswer((_) => c.future);
  const path = 'users/u1/streak_marks/20260903';

  test(
    'tanda terkirim lewat antrean selagi server menjawab → tidak terhapus',
    () async {
      await tandaiLokal(20260903);
      await sisipAntrean(db, path, SyncOperation.create);
      final jawaban = Completer<List<StreakMarkModel>>();
      jawab(jawaban);
      final f = repo.syncMarksFromRemote();
      await pumpEventQueue();
      await db.delete(db.syncQueue).go();
      await semuaTerkirim();
      jawaban.complete([]); // jawaban dari sebelum terkirim
      await f;
      expect(await hari(), [20260903]);
    },
  );

  test(
    'terkirim LANGSUNG (tanpa antrean) selagi server menjawab → tidak terhapus',
    () async {
      await tandaiLokal(20260903);
      final jawaban = Completer<List<StreakMarkModel>>();
      jawab(jawaban);
      final f = repo.syncMarksFromRemote();
      await pumpEventQueue();
      await semuaTerkirim();
      jawaban.complete([]);
      await f;
      expect(await hari(), [20260903]);
    },
  );

  test(
    'dibuat ulang dan terkirim selagi server menjawab → tidak terhapus',
    () async {
      await tandaiLokal(20260903);
      await semuaTerkirim();
      final jawaban = Completer<List<StreakMarkModel>>();
      jawab(jawaban);
      final f = repo.syncMarksFromRemote();
      await pumpEventQueue();
      await db
          .update(db.streakDayMarks)
          .write(
            StreakDayMarksCompanion(
              markedAt: Value(DateTime.utc(2026, 9, 3, 11)),
            ),
          );
      jawaban.complete([]);
      await f;
      expect(await hari(), [20260903]);
    },
  );

  test(
    'dibatalkan dan delete-nya terkirim selagi server menjawab → tidak muncul lagi',
    () async {
      await tandaiLokal(20260903);
      final jawaban = Completer<List<StreakMarkModel>>();
      jawab(jawaban);
      final f = repo.syncMarksFromRemote();
      await pumpEventQueue();
      await db.delete(db.streakDayMarks).go();
      jawaban.complete([mark(20260903)]);
      await f;
      expect(await hari(), isEmpty);
    },
  );

  test('delete masih antre → penanda tidak disisipkan', () async {
    await sisipAntrean(db, path, SyncOperation.delete);
    jawab(Completer()..complete([mark(20260903)]));
    await repo.syncMarksFromRemote();
    expect(await hari(), isEmpty);
  });

  test('tarikan gagal → penanda yang sudah terkirim tetap ada', () async {
    await tandaiLokal(20260903);
    await semuaTerkirim();
    when(
      () => remote.getMarks(sinceDayKey: any(named: 'sinceDayKey')),
    ).thenThrow(Exception('putus'));
    expect((await repo.syncMarksFromRemote()).isLeft(), isTrue);
    expect(await hari(), [20260903]);
  });

  test(
    'sudah terkirim sebelum tarikan, tidak ada di server → dihapus',
    () async {
      await tandaiLokal(20260903);
      await semuaTerkirim();
      jawab(Completer()..complete([]));
      await repo.syncMarksFromRemote();
      expect(await hari(), isEmpty);
    },
  );

  test('bertanda terkirim tetapi masih antre → tidak dihapus', () async {
    await tandaiLokal(20260903);
    await semuaTerkirim();
    await sisipAntrean(db, path, SyncOperation.create);
    jawab(Completer()..complete([]));
    await repo.syncMarksFromRemote();
    expect(await hari(), [20260903]);
  });
}
