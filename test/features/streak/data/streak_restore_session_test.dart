import 'dart:async';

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
    when(() => remote.deleteMark(any())).thenAnswer((_) async {});
    repo = StreakRepositoryImpl(
      local: local,
      remote: remote,
      network: network,
      auth: auth,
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
    await local.markSynced(20260902); // absen dari tarikan → calon dihapus

    await expectLater(
      local.applyRemoteMarks(
        [mark(20260903)],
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
    'sapuan selagi kiriman di udara → dokumen cloud tidak dihapus',
    () async {
      // Baris yang hilang karena SAPUAN bukan undo: menghapus dokumennya di
      // cloud berarti menghilangkan penanda akun yang baru logout.
      await tandaiLokal(20260902);
      when(
        () => remote.saveMark(any()),
      ).thenAnswer((_) async => db.clearAllLocalData());

      await repo.pushPendingMarks();

      verifyNever(() => remote.deleteMark(any()));
    },
  );
}
