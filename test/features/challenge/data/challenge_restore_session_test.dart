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
import 'package:penyintas_app/features/challenge/data/datasources/challenge_local_datasource.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_remote_datasource.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_settings_datasource.dart';
import 'package:penyintas_app/features/challenge/data/models/challenge_model.dart';
import 'package:penyintas_app/features/challenge/data/repositories/challenge_repository_impl.dart';
import 'package:penyintas_app/features/challenge/domain/entities/challenge_status.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_limitable_categories_usecase.dart';

import '../../../helpers/antrean.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Network extends Mock implements NetworkInfo {}

class _Remote extends Mock implements ChallengeRemoteDatasource {}

class _GetLimitable extends Mock implements GetLimitableCategoriesUseCase {}

ChallengeModel _model(int minggu) => ChallengeModel(
  weekKey: minggu,
  category: 'food',
  targetAmount: 115000,
  baselineAmount: 140000,
  status: ChallengeStatus.active,
  finalSpent: null,
  timezone: 'WIB',
  createdAt: DateTime.utc(2026, 8, 31),
  updatedAt: DateTime.utc(2026, 8, 31),
);

void main() {
  setUpAll(() => registerFallbackValue(_model(0)));

  late AppDatabase db;
  late SessionGuard sesi;
  late ChallengeLocalDatasourceImpl local;
  late _Remote remote;
  late ChallengeRepositoryImpl repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    local = ChallengeLocalDatasourceImpl(db);
    remote = _Remote();
    final auth = _Auth();
    final user = _User();
    final network = _Network();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    sesi = SessionGuard(db: db, auth: auth);
    when(() => network.isConnected).thenAnswer((_) async => true);
    repo = ChallengeRepositoryImpl(
      requestFlush: () async {},
      local: local,
      remote: remote,
      network: network,
      clock: FixedClock(DateTime(2026, 9, 7, 9)),
      getLimitable: _GetLimitable(),
      settings: ChallengeSettingsDatasourceImpl(db),
      session: sesi,
    );
  });
  tearDown(() => db.close());

  test('jawaban server tiba sesudah sapuan → tabel tetap kosong', () async {
    final jawaban = Completer<List<ChallengeModel>>();
    when(
      () => remote.fetchChallenges(any(), any()),
    ).thenAnswer((_) => jawaban.future);

    final f = repo.syncChallengesFromRemote();
    await pumpEventQueue();
    await db.clearAllLocalData();
    jawaban.complete([_model(20260831)]);

    final hasil = await f;
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    expect(await db.select(db.weeklyChallenges).get(), isEmpty);
  });

  test('sesi berganti di tengah transaksi → semua dokumen rollback', () async {
    await expectLater(
      local.mergeFromRemote(
        [_model(20260824), _model(20260831)],
        uid: 'u1',
        ensureCurrent: () => throw const SessionChangedException(),
      ),
      throwsA(isA<SessionChangedException>()),
    );
    expect(await db.select(db.weeklyChallenges).get(), isEmpty);
  });

  test('sesi berganti sesudah penulisan dimulai → tetap ditolak', () async {
    // Cek sekali di luar transaksi akan lolos di sini (TOCTOU, lih. T10.18).
    final token = sesi.capture()!;
    final f = local.mergeFromRemote(
      [_model(20260831)],
      uid: 'u1',
      ensureCurrent: () => sesi.ensureCurrent(token),
    );
    db.sessionEpoch++;
    await expectLater(f, throwsA(isA<SessionChangedException>()));
    expect(await db.select(db.weeklyChallenges).get(), isEmpty);
  });

  test('sesi tersegel → tidak menarik', () async {
    await db.clearAllLocalData();
    final hasil = await repo.syncChallengesFromRemote();
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    verifyNever(() => remote.fetchChallenges(any(), any()));
  });

  test('dorongan berhenti saat sesi berganti di antara dua kiriman', () async {
    await local.upsert(
      _model(20260824).toCompanion(keepResultSeenAt: null, isSynced: false),
    );
    await local.upsert(
      _model(20260831).toCompanion(keepResultSeenAt: null, isSynced: false),
    );
    when(() => remote.upsertChallenge(any(), any())).thenAnswer((_) async {
      db.sessionEpoch++;
    });

    await repo.pushPendingChallenges();

    verify(() => remote.upsertChallenge(any(), any())).called(1);
    final baris = await db.select(db.weeklyChallenges).get();
    expect(baris.where((r) => r.isSynced), isEmpty);
  });

  String pathTantangan(int minggu) => 'users/u1/challenges/$minggu';
  Future<void> barisLokal(DateTime updatedAt, {required bool isSynced}) =>
      local.upsert(
        _model(20260831)
            .toCompanion(keepResultSeenAt: null, isSynced: isSynced)
            .copyWith(updatedAt: Value(updatedAt)),
      );
  void stubTarikan(List<ChallengeModel> isi) => when(
    () => remote.fetchChallenges(any(), any()),
  ).thenAnswer((_) async => isi);

  test('cloud menang → item antrean lama ikut dihapus', () async {
    await barisLokal(DateTime.utc(2026, 8, 30), isSynced: false);
    await sisipAntrean(db, pathTantangan(20260831), SyncOperation.create);
    await sisipAntrean(db, pathTantangan(20260824), SyncOperation.create);
    stubTarikan([_model(20260831)]);
    await repo.syncChallengesFromRemote();
    expect(
      (await db.select(db.syncQueue).get()).single.collectionPath,
      pathTantangan(20260824),
    );
  });

  test('lokal lebih baru, tidak antre → isSynced false', () async {
    await barisLokal(DateTime.utc(2026, 9, 1), isSynced: true);
    stubTarikan([_model(20260831)]);
    await repo.syncChallengesFromRemote();
    expect(
      (await db.select(db.weeklyChallenges).getSingle()).isSynced,
      isFalse,
    );
  });

  test('lokal lebih baru dan masih antre → antreannya dibiarkan', () async {
    await barisLokal(DateTime.utc(2026, 9, 1), isSynced: false);
    await sisipAntrean(db, pathTantangan(20260831), SyncOperation.create);
    stubTarikan([_model(20260831)]);
    await repo.syncChallengesFromRemote();
    expect(await db.select(db.syncQueue).get(), hasLength(1));
  });

  test('isi seri → isSynced tidak berubah', () async {
    await barisLokal(DateTime.utc(2026, 8, 31), isSynced: true);
    stubTarikan([_model(20260831)]);
    await repo.syncChallengesFromRemote();
    expect((await db.select(db.weeklyChallenges).getSingle()).isSynced, isTrue);
  });
}
