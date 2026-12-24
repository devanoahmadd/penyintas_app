import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_local_datasource.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_remote_datasource.dart';
import 'package:penyintas_app/features/preferences/data/models/preferences_model.dart';
import 'package:penyintas_app/features/preferences/data/repositories/preferences_repository_impl.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';

class _MockLocal extends Mock implements PreferencesLocalDatasource {}

class _MockRemote extends Mock implements PreferencesRemoteDatasource {}

class _MockSession extends Mock implements SessionGuard {}

class _FakePrefs extends Fake implements PreferencesEntity {}

void main() {
  late _MockLocal local;
  late _MockRemote remote;
  late _MockSession session;
  late PreferencesRepositoryImpl repo;

  setUpAll(() {
    registerFallbackValue(_FakePrefs());
    registerFallbackValue(const SessionToken('u1', 0));
    registerFallbackValue(() {});
  });
  setUp(() {
    local = _MockLocal();
    remote = _MockRemote();
    session = _MockSession();
    when(() => session.capture()).thenReturn(const SessionToken('u1', 0));
    when(() => session.isCurrent(any())).thenReturn(true);
    repo = PreferencesRepositoryImpl(
      local: local,
      remote: remote,
      session: session,
      mirrorTimeout: const Duration(milliseconds: 50),
    );
    // T-1 default stubs (override per-test bila perlu).
    when(() => local.markMirrored(any())).thenAnswer((_) async {});
    when(() => local.hasPendingMirror()).thenAnswer((_) async => true);
  });

  void stubSeed({bool hasil = true}) => when(
    () => local.seed(
      any(),
      ensureCurrent: any(named: 'ensureCurrent'),
      mirroredAtMs: any(named: 'mirroredAtMs'),
    ),
  ).thenAnswer((_) async => hasil);

  PreferencesEntity hasilSeed() =>
      verify(
            () => local.seed(
              captureAny(),
              ensureCurrent: any(named: 'ensureCurrent'),
              mirroredAtMs: any(named: 'mirroredAtMs'),
            ),
          ).captured.single
          as PreferencesEntity;

  /// "Tidak menulis" berarti DUA-duanya: penulis lama dan penulis restore.
  void takMenulis() {
    verifyNever(() => local.write(any()));
    verifyNever(
      () => local.seed(
        any(),
        ensureCurrent: any(named: 'ensureCurrent'),
        mirroredAtMs: any(named: 'mirroredAtMs'),
      ),
    );
  }

  test('read(): local ada → kembalikan local', () async {
    when(() => local.read()).thenAnswer(
      (_) async =>
          PreferencesEntity.defaults.copyWith(timezone: 'Europe/Moscow'),
    );
    final got = await repo.read();
    expect(got.timezone, 'Europe/Moscow');
  });

  test('read(): local kosong → defaults', () async {
    when(() => local.read()).thenAnswer((_) async => null);
    final got = await repo.read();
    expect(got, PreferencesEntity.defaults);
  });

  test(
    'save(): tulis local LALU mirror LALU markMirrored, return Right(unit)',
    () async {
      when(() => local.write(any())).thenAnswer((_) async {});
      when(() => remote.mirror(any())).thenAnswer((_) async {});
      final r = await repo.save(PreferencesEntity.defaults);
      expect(r, const Right(unit));
      verifyInOrder([
        () => local.write(any()),
        () => remote.mirror(any()),
        () => local.markMirrored(
          any(),
        ), // T-1: tandai clean setelah mirror sukses
      ]);
    },
  );

  test(
    'save(): mirror gagal → local tetap tersimpan, return Right(unit) (non-fatal)',
    () async {
      when(() => local.write(any())).thenAnswer((_) async {});
      when(() => remote.mirror(any())).thenThrow(Exception('offline'));
      final r = await repo.save(PreferencesEntity.defaults);
      expect(r, const Right(unit));
      verify(() => local.write(any())).called(1);
      verifyNever(
        () => local.markMirrored(any()),
      ); // T-1: gagal → tetap dirty (retry launch)
    },
  );

  test('save(): mirror macet → Right sesudah mirrorTimeout, tidak ditandai '
      'terkirim', () async {
    when(() => local.write(any())).thenAnswer((_) async {});
    when(
      () => remote.mirror(any()),
    ).thenAnswer((_) => Completer<void>().future);

    final r = await repo
        .save(PreferencesEntity.defaults)
        .timeout(const Duration(seconds: 2));

    expect(r, const Right(unit));
    verifyNever(() => local.markMirrored(any()));
  });

  test('save(): local gagal → Left(CacheFailure)', () async {
    when(() => local.write(any())).thenThrow(Exception('disk full'));
    final r = await repo.save(PreferencesEntity.defaults);
    expect(r.isLeft(), true);
    verifyNever(() => remote.mirror(any()));
  });

  group('syncOnLaunch', () {
    PreferencesModel completedRemote() => PreferencesModel.fromEntity(
      PreferencesEntity.defaults.copyWith(
        timezone: 'Europe/Moscow',
        currentCountry: 'RU',
        currentCity: 'Moscow',
        isPerantau: true,
        profileCompleted: true,
      ),
    );

    test(
      'bootstrap: local belum selesai + remote selesai → seed local dari remote',
      () async {
        when(() => local.read()).thenAnswer(
          (_) async => PreferencesEntity.defaults,
        ); // profileCompleted=false
        when(() => remote.fetch()).thenAnswer((_) async => completedRemote());
        stubSeed();
        when(() => remote.mirror(any())).thenAnswer((_) async {});

        final r = await repo.syncOnLaunch(budgetOnboardingCompleted: false);
        expect(r, const Right(unit));
        final seeded = hasilSeed();
        expect(seeded.profileCompleted, true);
        expect(seeded.timezone, 'Europe/Moscow'); // dipulihkan dari cloud
      },
    );

    test(
      'ratchet + DIRTY: local selesai & belum tersinkron → mirror retry (T-1)',
      () async {
        when(() => local.read()).thenAnswer(
          (_) async =>
              PreferencesEntity.defaults.copyWith(profileCompleted: true),
        );
        when(
          () => local.hasPendingMirror(),
        ).thenAnswer((_) async => true); // dirty
        when(() => remote.mirror(any())).thenAnswer((_) async {});

        final r = await repo.syncOnLaunch(budgetOnboardingCompleted: true);
        expect(r, const Right(unit));
        verifyNever(
          () => remote.fetch(),
        ); // local authoritative → tak baca remote
        verify(
          () => remote.mirror(any()),
        ).called(1); // dirty → retry mirror best-effort
      },
    );

    test(
      'T-1 anti-clobber: local selesai & CLEAN → TAK mirror (cloud tak ditimpa)',
      () async {
        when(() => local.read()).thenAnswer(
          (_) async =>
              PreferencesEntity.defaults.copyWith(profileCompleted: true),
        );
        when(
          () => local.hasPendingMirror(),
        ).thenAnswer((_) async => false); // clean

        final r = await repo.syncOnLaunch(budgetOnboardingCompleted: true);
        expect(r, const Right(unit));
        verifyNever(() => remote.fetch());
        verifyNever(
          () => remote.mirror(any()),
        ); // KRUSIAL: clean → cloud (device lain) tak ditimpa
      },
    );

    test(
      'smart-default akun lama: local belum + remote null + budget selesai → set profileCompleted',
      () async {
        when(
          () => local.read(),
        ).thenAnswer((_) async => PreferencesEntity.defaults);
        when(
          () => remote.fetch(),
        ).thenAnswer((_) async => null); // belum ada doc preferences
        stubSeed();
        when(() => remote.mirror(any())).thenAnswer((_) async {});

        final r = await repo.syncOnLaunch(budgetOnboardingCompleted: true);
        expect(r, const Right(unit));
        final written = hasilSeed();
        expect(
          written.profileCompleted,
          true,
          reason: 'akun lama tak dipaksa ulang profil',
        );
      },
    );

    test(
      'user baru: local belum + remote null + budget belum → TAK set profileCompleted',
      () async {
        when(
          () => local.read(),
        ).thenAnswer((_) async => PreferencesEntity.defaults);
        when(() => remote.fetch()).thenAnswer((_) async => null);
        when(() => remote.mirror(any())).thenAnswer((_) async {});

        final r = await repo.syncOnLaunch(budgetOnboardingCompleted: false);
        expect(r, const Right(unit));
        takMenulis(); // biar guard → needsProfile
      },
    );

    test('mirror gagal → tetap Right (non-fatal, W5)', () async {
      when(() => local.read()).thenAnswer(
        (_) async =>
            PreferencesEntity.defaults.copyWith(profileCompleted: true),
      );
      when(() => remote.mirror(any())).thenThrow(Exception('offline'));
      final r = await repo.syncOnLaunch(budgetOnboardingCompleted: true);
      expect(r, const Right(unit));
    });

    // F-D1, harapannya diganti: GAGAL kini `Left`, bukan `Right`. Dulu
    // pemanggil tidak bisa membedakannya dari "cloud terbukti kosong", lalu
    // form profil kosong terbuka untuk akun yang datanya ada (#319).
    test('fetch GAGAL → Left, tak menulis, tak mirror', () async {
      when(
        () => local.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(() => remote.fetch()).thenThrow(Exception('unavailable'));

      final r = await repo.syncOnLaunch(budgetOnboardingCompleted: true);

      expect(r.isLeft(), isTrue);
      takMenulis();
      verifyNever(() => remote.mirror(any()));
    });

    test('lokal gagal dibaca → Left', () async {
      when(() => local.read()).thenThrow(Exception('db'));
      final r = await repo.syncOnLaunch(budgetOnboardingCompleted: false);
      expect(r.isLeft(), isTrue);
    });

    test('sesi tidak sah → Left(SessionChangedFailure), remote tak '
        'dipanggil', () async {
      when(
        () => local.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(() => session.capture()).thenReturn(null);

      final r = await repo.syncOnLaunch(budgetOnboardingCompleted: false);

      expect(r.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
      verifyNever(() => remote.fetch());
    });

    // F-D2 diganti: isian parsial kini MASUK ke lokal supaya formnya terisi.
    // Yang tetap dilarang adalah mirror: full-doc set akan menimpa cloud.
    test('remote ada tapi belum selesai → isian parsial masuk lokal, '
        'profileCompleted tetap false, TAK mirror', () async {
      when(
        () => local.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(() => remote.fetch()).thenAnswer(
        (_) async => PreferencesModel.fromEntity(
          PreferencesEntity.defaults.copyWith(
            currentCountry: 'ID',
            currentCity: 'Jakarta',
          ),
        ),
      );
      stubSeed();

      final r = await repo.syncOnLaunch(budgetOnboardingCompleted: true);

      expect(r, const Right(unit));
      final p = hasilSeed();
      expect(p.currentCity, 'Jakarta');
      expect(p.profileCompleted, isFalse);
      verifyNever(() => remote.mirror(any()));
    });

    test('cloud kosong + budget selesai, tetapi profil disimpan selagi '
        'tarikan → TAK mirror', () async {
      when(
        () => local.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(() => remote.fetch()).thenAnswer((_) async => null);
      stubSeed(hasil: false);

      await repo.syncOnLaunch(budgetOnboardingCompleted: true);
      await pumpEventQueue();

      verifyNever(() => remote.mirror(any()));
    });

    test('sesi berganti sebelum smart-default → tak mirror ke akun '
        'baru', () async {
      when(
        () => local.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(() => remote.fetch()).thenAnswer((_) async => null);
      stubSeed();
      when(() => session.isCurrent(any())).thenReturn(false);

      await repo.syncOnLaunch(budgetOnboardingCompleted: true);
      await pumpEventQueue();

      verifyNever(() => remote.mirror(any()));
    });

    // Pengganti test F-D4 "Temuan 2". Aturan lama menolak profil selesai tanpa
    // kota di zona bawaan, padahal semua isian form memang opsional (#321):
    // pengguna lama dipaksa mengisi ulang sesudah pasang ulang.
    Map<String, dynamic> dokumenTanpaKota({required String timezone}) => {
      'timezone': timezone,
      'baseCurrency': 'IDR',
      'homeCurrency': 'IDR',
      'language': 'id',
      'currentCountry': 'ID',
      'homeCountry': 'ID',
      'isPerantau': false,
      'profileCompleted': true,
      'schemaVersion': 1,
    };

    test('#321: remote completed tanpa kota di Asia/Jakarta → SEED', () async {
      when(
        () => local.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      // Lewat fromFirestore: jalur produksi, bukan fromEntity.
      when(() => remote.fetch()).thenAnswer(
        (_) async => PreferencesModel.fromFirestore(
          dokumenTanpaKota(timezone: 'Asia/Jakarta'),
        ),
      );
      stubSeed();

      final r = await repo.syncOnLaunch(budgetOnboardingCompleted: false);
      expect(r, const Right(unit));
      final seeded = hasilSeed();
      expect(seeded.profileCompleted, true);
      expect(seeded.currentCity, isNull);
    });

    test('#321: remote completed berzona "WIB" → parsial, timezone '
        'Asia/Jakarta, profileCompleted false', () async {
      when(
        () => local.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(() => remote.fetch()).thenAnswer(
        (_) async =>
            PreferencesModel.fromFirestore(dokumenTanpaKota(timezone: 'WIB')),
      );
      stubSeed();

      await repo.syncOnLaunch(budgetOnboardingCompleted: false);

      final p = hasilSeed();
      expect(p.profileCompleted, isFalse);
      expect(p.timezone, 'Asia/Jakarta');
      verifyNever(() => remote.mirror(any()));
    });

    test(
      'F-D4 (Temuan 2): remote completed dgn kota asli → SEED (gerbang lolos utk profil sahih)',
      () async {
        when(
          () => local.read(),
        ).thenAnswer((_) async => PreferencesEntity.defaults);
        when(() => remote.fetch()).thenAnswer(
          (_) async => PreferencesModel.fromFirestore(const {
            'timezone': 'Asia/Jakarta',
            'baseCurrency': 'IDR',
            'homeCurrency': 'IDR',
            'language': 'id',
            'currentCountry': 'ID',
            'currentCity': 'Jakarta',
            'homeCountry': 'ID',
            'isPerantau': false,
            'profileCompleted': true,
            'schemaVersion': 1,
          }),
        );
        stubSeed();
        when(() => remote.mirror(any())).thenAnswer((_) async {});

        final r = await repo.syncOnLaunch(budgetOnboardingCompleted: false);
        expect(r, const Right(unit));
        final seeded = hasilSeed();
        expect(seeded.profileCompleted, true);
        expect(seeded.currentCity, 'Jakarta');
      },
    );
  });
}
