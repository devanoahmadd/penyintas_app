import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';
import 'package:penyintas_app/features/auth/data/datasources/user_settings_remote_datasource.dart';
import 'package:penyintas_app/features/auth/data/models/user_settings_model.dart';
import 'package:penyintas_app/features/auth/data/repositories/user_settings_repository_impl.dart';

class MockRemote extends Mock implements UserSettingsRemoteDatasource {}

class FakeUserSettingsModel extends Fake implements UserSettingsModel {}

AppDatabase _openTestDb() => AppDatabase(NativeDatabase.memory());

void main() {
  late AppDatabase db;
  late MockRemote remote;
  late UserSettingsRepositoryImpl repo;

  setUpAll(() => registerFallbackValue(FakeUserSettingsModel()));

  setUp(() {
    db = _openTestDb();
    remote = MockRemote();
    repo = UserSettingsRepositoryImpl(
      db: db,
      remote: remote,
      syncTimeout: const Duration(milliseconds: 200),
      pushTimeout: const Duration(milliseconds: 20),
    );
  });

  tearDown(() => db.close());

  Future<void> seedLocal({required bool completed, int income = 0}) async {
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion(
            id: const Value(1),
            onboardingCompleted: Value(completed),
            monthlyIncome: Value(income),
          ),
        );
  }

  group('wipeLocalData', () {
    test('mengosongkan tabel dan return Right(unit)', () async {
      await seedLocal(completed: true, income: 500000);

      final result = await repo.wipeLocalData();

      expect(result, const Right(unit));
      expect(await db.select(db.appSettings).get(), isEmpty);
      expect(db.sessionSealed, isTrue); // baru dibuka bind akun berikutnya
    });

    test('T14A.17 · sapuan gagal → Left, segel TERBUKA, data utuh', () async {
      await seedLocal(completed: true, income: 500000);
      await db.customStatement(
        'CREATE TRIGGER gagal BEFORE DELETE ON app_settings '
        "BEGIN SELECT RAISE(ABORT, 'gagal'); END",
      );

      final result = await repo.wipeLocalData();

      expect(result.isLeft(), isTrue);
      expect(db.sessionSealed, isFalse);
      expect(await db.select(db.appSettings).get(), hasLength(1));
    });

    // Hapus akun: akunnya sudah tidak ada, jadi tidak ada lagi yang boleh
    // menulis walau sapuannya gagal.
    test('keepSealedOnFailure: gagal → segel tetap tertutup', () async {
      await seedLocal(completed: true, income: 500000);
      await db.customStatement(
        'CREATE TRIGGER gagal BEFORE DELETE ON app_settings '
        "BEGIN SELECT RAISE(ABORT, 'gagal'); END",
      );

      final result = await repo.wipeLocalData(keepSealedOnFailure: true);

      expect(result.isLeft(), isTrue);
      expect(db.sessionSealed, isTrue);
    });

    test('signingOutUid diteruskan ke sapuan', () async {
      await repo.wipeLocalData(signingOutUid: 'u1');
      final baris = await db.select(db.localMeta).getSingle();
      expect(baris.key, kLocalMetaSignOutPendingUid);
      expect(baris.value, 'u1');
    });
  });

  group('syncFromRemote', () {
    // Pengganti test yang mengunci `_writeIdentity`. Penanda dari cloud tidak
    // lagi ditulis ke lokal: `saveBudgetSettings` sudah menulisnya bersama
    // budgetnya. Menulis penanda tanpa budget membuat app mengira onboarding
    // selesai padahal budgetnya gagal ditarik.
    test('identitas cloud selesai → penanda lokal tidak berubah', () async {
      await seedLocal(completed: false, income: 2000000);
      when(() => remote.fetchUserSettings()).thenAnswer(
        (_) async => const UserSettingsModel(onboardingCompleted: true),
      );

      expect(await repo.syncFromRemote(), const Right(unit));

      final row = await db.select(db.appSettings).getSingle();
      expect(row.onboardingCompleted, false);
      expect(row.monthlyIncome, 2000000);
      verifyNever(() => remote.saveUserSettings(any()));
    });

    test('dorongan identitas yang macet dibatasi waktu', () async {
      await seedLocal(completed: true);
      when(() => remote.fetchUserSettings()).thenAnswer((_) async => null);
      when(
        () => remote.saveUserSettings(any()),
      ).thenAnswer((_) => Completer<void>().future);

      final hasil = await repo.syncFromRemote().timeout(
        const Duration(seconds: 2),
      );
      expect(hasil, const Right(unit));
    });

    test('remote null + lokal completed → push lokal (self-heal)', () async {
      await seedLocal(completed: true);
      when(() => remote.fetchUserSettings()).thenAnswer((_) async => null);
      when(() => remote.saveUserSettings(any())).thenAnswer((_) async {});

      final result = await repo.syncFromRemote();

      expect(result, const Right(unit));
      final captured =
          verify(() => remote.saveUserSettings(captureAny())).captured.single
              as UserSettingsModel;
      expect(captured.onboardingCompleted, true);
    });

    test('remote null + lokal belum completed → no-op', () async {
      await seedLocal(completed: false);
      when(() => remote.fetchUserSettings()).thenAnswer((_) async => null);

      final result = await repo.syncFromRemote();

      expect(result, const Right(unit));
      verifyNever(() => remote.saveUserSettings(any()));
    });

    test(
      'remote ada dengan false → ratchet: tidak overwrite lokal (false diabaikan)',
      () async {
        // Seed local dengan onboardingCompleted=true (misal: dari budget sync)
        await seedLocal(completed: true, income: 5000000);
        when(() => remote.fetchUserSettings()).thenAnswer(
          (_) async => const UserSettingsModel(onboardingCompleted: false),
        );

        await repo.syncFromRemote();

        // _writeIdentity tidak boleh menulis false ke lokal — ratchet one-way
        final row = await (db.select(
          db.appSettings,
        )..where((t) => t.id.equals(1))).getSingleOrNull();
        expect(row!.onboardingCompleted, true); // tetap true
        expect(row.monthlyIncome, 5000000); // tidak ter-reset
      },
    );

    test('remote timeout → Right(unit) (non-blocking)', () async {
      when(() => remote.fetchUserSettings()).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(seconds: 2));
        return null;
      });

      final result = await repo.syncFromRemote();

      expect(result, const Right(unit));
    });

    test('remote throw → Right(unit) (non-blocking)', () async {
      when(() => remote.fetchUserSettings()).thenThrow(Exception('boom'));

      final result = await repo.syncFromRemote();

      expect(result, const Right(unit));
    });
  });

  group('pushToRemote', () {
    test('baca lokal lalu push ke remote, return Right(unit)', () async {
      await seedLocal(completed: true);
      when(() => remote.saveUserSettings(any())).thenAnswer((_) async {});

      final result = await repo.pushToRemote();

      expect(result, const Right(unit));
      final captured =
          verify(() => remote.saveUserSettings(captureAny())).captured.single
              as UserSettingsModel;
      expect(captured.onboardingCompleted, true);
    });
  });

  test('pushToRemote macet → Left sesudah batas waktu', () async {
    await seedLocal(completed: true);
    when(
      () => remote.saveUserSettings(any()),
    ).thenAnswer((_) => Completer<void>().future);
    final hasil = await repo.pushToRemote().timeout(const Duration(seconds: 2));
    expect(hasil.isLeft(), isTrue);
  });
}
