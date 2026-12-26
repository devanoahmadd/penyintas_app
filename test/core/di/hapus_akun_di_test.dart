import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dartz/dartz.dart' hide State;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/di/injection_container.dart' as di;
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/pending_exit.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:penyintas_app/features/challenge/domain/entities/challenge_status.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_remote_datasource.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_local_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import '../../helpers/prefs_tiruan.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Functions extends Mock implements FirebaseFunctions {}

class _Net extends Mock implements NetworkInfo {}

class _Koneksi extends Mock implements Connectivity {}

class _Remote extends Mock implements NotificationRemoteDatasource {}

/// Pemasangan sungguhan dari `di.init`; hanya tepi luarnya (Firebase, koneksi)
/// yang diganti.
void main() {
  setUpAll(() => registerFallbackValue(() => true));

  TestWidgetsFlutterBinding.ensureInitialized();
  final sl = di.sl;
  late AppDatabase db;
  late _Auth auth;
  late _User user;
  late _Remote remote;
  late FakeFirebaseFirestore fs;

  void ganti<T extends Object>(T palsu) {
    sl.unregister<T>();
    sl.registerSingleton<T>(palsu);
  }

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = PrefsTiruan();
    db = AppDatabase(NativeDatabase.memory());
    await di.init(db: db);
    auth = _Auth();
    user = _User();
    remote = _Remote();
    fs = FakeFirebaseFirestore();
    final net = _Net();
    final koneksi = _Koneksi();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    when(() => auth.authStateChanges()).thenAnswer((_) => Stream.value(user));
    when(() => net.isConnected).thenAnswer((_) async => true);
    when(
      () => koneksi.onConnectivityChanged,
    ).thenAnswer((_) => const Stream.empty());
    when(() => remote.getFcmToken()).thenAnswer((_) async => 'tok');
    when(
      () => remote.registerToken(
        any(),
        any(),
        stillValid: any(named: 'stillValid'),
      ),
    ).thenAnswer((_) async {});
    ganti<FirebaseAuth>(auth);
    ganti<FirebaseFirestore>(fs);
    ganti<NetworkInfo>(net);
    ganti<Connectivity>(koneksi);
    ganti<FirebaseFunctions>(_Functions());
    ganti<NotificationRemoteDatasource>(remote);
    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            itemId: 'g1',
            collectionPath: 'users/u1/goals/g1',
            data: '{"id":"g1"}',
            operation: SyncOperation.create,
            createdAt: DateTime.now(),
          ),
        );
  });
  tearDown(() async {
    await sl.reset();
    await db.close();
  });

  Future<void> kirimSemua() async {
    await sl<SyncService>().requestFlush();
    final hasil = await sl<NotificationRepository>().registerToken('u1');
    expect(hasil, const Right<Failure, void>(null));
  }

  test('selama penanda ada: registerToken dan SyncService tidak mengirim '
      'apa pun', () async {
    await sl<AccountDeletionMarker>().mark('u1', DeletionStage.requested);
    await kirimSemua();
    verifyNever(
      () => remote.registerToken(
        any(),
        any(),
        stillValid: any(named: 'stillValid'),
      ),
    );
    expect(await db.select(db.syncQueue).get(), hasLength(1));
  });

  test('dialog logout menghitung keempat sumber', () async {
    await db.delete(db.syncQueue).go();
    final perubahan = sl<UnsentChanges>();
    expect(await perubahan.hasAny(), isFalse);

    final waktu = DateTime.utc(2026, 12, 21);
    final isi = <Future<void> Function()>[
      () => db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              txId: 't1',
              amount: 1,
              category: 'food',
              type: 'expense',
              date: waktu,
              createdAt: waktu,
              updatedAt: waktu,
            ),
          ),
      () => db
          .into(db.streakDayMarks)
          .insert(
            StreakDayMarksCompanion.insert(
              dayKey: const Value(20261221),
              markedAt: waktu,
              timezone: 'WIB',
            ),
          ),
      () => db
          .into(db.weeklyChallenges)
          .insert(
            WeeklyChallengesCompanion.insert(
              weekKey: const Value(20261221),
              status: ChallengeStatus.held,
              timezone: 'WIB',
              createdAt: waktu,
              updatedAt: waktu,
            ),
          ),
      () => sl<PreferencesLocalDatasource>().write(
        PreferencesEntity.defaults.copyWith(profileCompleted: true),
      ),
    ];
    for (final (i, tulis) in isi.indexed) {
      await tulis();
      expect(await perubahan.hasAny(), isTrue, reason: 'sumber ke-$i');
      await db.delete(db.transactions).go();
      await db.delete(db.streakDayMarks).go();
      await db.delete(db.weeklyChallenges).go();
      expect(await perubahan.hasAny(), i == 3, reason: 'sesudah dihapus');
    }
  });

  test('tanpa penanda: keduanya mengirim', () async {
    await kirimSemua();
    verify(
      () => remote.registerToken(
        'u1',
        'tok',
        stillValid: any(named: 'stillValid'),
      ),
    ).called(1);
    expect(await db.select(db.syncQueue).get(), isEmpty);
  });

  test('app dibuka lagi dengan penanda pasti: PendingExit memuatnya, '
      'mengeluarkan pengguna, dan mengosongkan antrean', () async {
    await SharedPreferencesAsyncPlatform.instance!.setString(
      'account_deletion_pending',
      '{"uid":"u1","stage":"confirmed","requestedAt":0}',
      const SharedPreferencesOptions(),
    );
    when(() => auth.signOut()).thenAnswer((_) async {
      when(() => auth.currentUser).thenReturn(null);
    });
    await sl<PendingExit>().run();
    verify(() => auth.signOut()).called(1);
    expect(await db.select(db.syncQueue).get(), isEmpty);
    expect(sl<AccountDeletionMarker>().current, isNull);
  });

  test('"Kembali ke app" → catatan streak ditandai, antrean dan token yang '
      'tertahan dikirim', () async {
    await db
        .into(db.streakDayMarks)
        .insert(
          StreakDayMarksCompanion.insert(
            markedAt: DateTime.utc(2026, 9, 2),
            timezone: 'WIB',
          ),
        );
    await db.customStatement('UPDATE streak_day_marks SET is_synced = 1');
    // Permintaan lama, supaya "akun masih ada" langsung dipercaya.
    await sl<AccountDeletionMarker>().mark('u1', DeletionStage.requested);
    await SharedPreferencesAsyncPlatform.instance!.setString(
      'account_deletion_pending',
      '{"uid":"u1","stage":"requested","requestedAt":0}',
      const SharedPreferencesOptions(),
    );
    await sl<AccountDeletionMarker>().load();
    when(() => user.reload()).thenAnswer((_) async {});

    final penentu = sl<AccountDeletionResolver>()..start();
    await penentu.check();
    expect(penentu.wait, DeletionWait.incomplete);
    expect(await penentu.release(), isTrue);
    await pumpEventQueue();

    final catatan = await db.select(db.streakDayMarks).getSingle();
    expect(catatan.isSynced, isFalse);
    verify(
      () => remote.registerToken(
        'u1',
        'tok',
        stillValid: any(named: 'stillValid'),
      ),
    ).called(1);
    expect(await db.select(db.syncQueue).get(), isEmpty);
    penentu.dispose();
  });
}
