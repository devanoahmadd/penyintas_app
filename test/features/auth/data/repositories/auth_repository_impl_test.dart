import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/auth/data/datasources/account_deletion_marker_impl.dart';
import 'package:penyintas_app/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:penyintas_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../helpers/prefs_tiruan.dart';

class MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

void main() {
  late MockAuthRemoteDataSource remote;
  late AuthRepositoryImpl repository;
  late PrefsTiruan prefs;
  late AccountDeletionMarkerImpl penanda;
  late DateTime jam;
  String? uidAktif;

  setUpAll(() => registerFallbackValue((String _) => true));

  setUp(() {
    remote = MockAuthRemoteDataSource();
    prefs = PrefsTiruan();
    SharedPreferencesAsyncPlatform.instance = prefs;
    jam = DateTime.utc(2026, 12, 25);
    uidAktif = 'u1';
    penanda = AccountDeletionMarkerImpl(
      SharedPreferencesAsync(),
      clock: () => jam,
    );
    repository = AuthRepositoryImpl(
      remoteDataSource: remote,
      deletionMarker: penanda,
      currentUid: () => uidAktif,
    );
  });

  group('deleteAccount', () {
    test(
      'password terisi → reauthenticate(password) lalu callDeleteAccount',
      () async {
        when(
          () => remote.reauthenticate(password: any(named: 'password')),
        ).thenAnswer((_) async {});
        when(() => remote.callDeleteAccount()).thenAnswer((_) async {});

        final result = await repository.deleteAccount(password: 'rahasia1');

        expect(result.isRight(), isTrue);
        verify(() => remote.reauthenticate(password: 'rahasia1')).called(1);
        verify(() => remote.callDeleteAccount()).called(1);
        verifyNever(() => remote.reauthenticateWithGoogle());
      },
    );

    test(
      'password null → reauthenticateWithGoogle lalu callDeleteAccount',
      () async {
        when(
          () => remote.reauthenticateWithGoogle(),
        ).thenAnswer((_) async => true);
        when(() => remote.callDeleteAccount()).thenAnswer((_) async {});

        final result = await repository.deleteAccount(password: null);

        expect(result.isRight(), isTrue);
        verify(() => remote.reauthenticateWithGoogle()).called(1);
        verify(() => remote.callDeleteAccount()).called(1);
        verifyNever(
          () => remote.reauthenticate(password: any(named: 'password')),
        );
      },
    );

    test(
      'jalur Google dibatalkan → Left AuthFailure, akun TIDAK dihapus',
      () async {
        when(
          () => remote.reauthenticateWithGoogle(),
        ).thenAnswer((_) async => false);

        final result = await repository.deleteAccount(password: null);

        expect(result.isLeft(), isTrue);
        result.fold(
          (failure) => expect(failure, isA<AuthFailure>()),
          (_) => fail('seharusnya Left'),
        );
        verifyNever(() => remote.callDeleteAccount());
      },
    );

    test('AuthException dari reauth → Left AuthFailure', () async {
      when(
        () => remote.reauthenticateWithGoogle(),
      ).thenThrow(const AuthException('Sesi tidak ditemukan. Login ulang.'));

      final result = await repository.deleteAccount(password: null);

      expect(result.isLeft(), isTrue);
      verifyNever(() => remote.callDeleteAccount());
    });
  });

  group('deleteAccount — penanda', () {
    late List<DeletionStage?> tahapSaatDipanggil;

    setUp(() {
      tahapSaatDipanggil = [];
      when(
        () => remote.reauthenticate(password: any(named: 'password')),
      ).thenAnswer((_) async {});
      when(() => remote.callDeleteAccount()).thenAnswer((_) async {
        // Dibaca dari disk: penanda harus selamat bila app mati saat ini.
        final diDisk = AccountDeletionMarkerImpl(SharedPreferencesAsync());
        await diDisk.load();
        tahapSaatDipanggil.add(diDisk.current?.stage);
      });
    });

    Future<Either<Failure, void>> hapus() =>
        repository.deleteAccount(password: 'rahasia1');

    Failure galat(Either<Failure, void> e) =>
        e.fold((f) => f, (_) => fail('seharusnya Left'));

    test('konfirmasi identitas gagal atau offline → tidak ada penanda, server '
        'tidak dipanggil', () async {
      when(
        () => remote.reauthenticate(password: any(named: 'password')),
      ).thenThrow(const AuthException('Tidak ada koneksi.'));
      expect(galat(await hapus()), isA<AuthFailure>());
      expect(penanda.current, isNull);
      verifyNever(() => remote.callDeleteAccount());
    });

    test('penanda requested tersimpan sebelum server dipanggil; berhasil → '
        'confirmed', () async {
      expect((await hapus()).isRight(), isTrue);
      expect(tahapSaatDipanggil, [DeletionStage.requested]);
      expect(penanda.current!.uid, 'u1');
      expect(penanda.current!.stage, DeletionStage.confirmed);
    });

    test('penanda gagal disimpan → server tidak dipanggil, Left', () async {
      prefs.gagalTulis = 99;
      expect(
        galat(await hapus()).message,
        'Penghapusan belum bisa dimulai. Coba lagi ya.',
      );
      expect(penanda.current, isNull);
      verifyNever(() => remote.callDeleteAccount());
    });

    test('ditolak → pesan server, penanda hilang', () async {
      when(
        () => remote.callDeleteAccount(),
      ).thenThrow(const AuthException('Login dulu.'));
      final f = galat(await hapus());
      expect(f, isA<AuthFailure>());
      expect(f.message, 'Login dulu.');
      expect(penanda.current, isNull);
    });

    for (final e in <Object>[
      const AccountDeletionUncertainException(),
      StateError('galat plugin'),
    ]) {
      test('${e.runtimeType} → AccountDeletionUncertainFailure, penanda '
          'requested tetap', () async {
        when(() => remote.callDeleteAccount()).thenThrow(e);
        expect(galat(await hapus()), isA<AccountDeletionUncertainFailure>());
        expect(penanda.current!.stage, DeletionStage.requested);
      });
    }

    group('percobaan ulang', () {
      setUp(() async {
        when(
          () => remote.callDeleteAccount(),
        ).thenThrow(const AccountDeletionUncertainException());
        await hapus();
        jam = jam.add(const Duration(minutes: 5));
      });

      test('ditolak → penanda dari percobaan pertama tetap', () async {
        when(
          () => remote.callDeleteAccount(),
        ).thenThrow(const AuthException('Login dulu.'));
        expect(galat(await hapus()), isA<AuthFailure>());
        expect(penanda.current!.stage, DeletionStage.requested);
      });

      test('gagal disimpan → penanda pertama tetap', () async {
        clearInteractions(remote);
        prefs.gagalTulis = 99;
        expect((await hapus()).isLeft(), isTrue);
        verifyNever(() => remote.callDeleteAccount());
        expect(
          penanda.current!.requestedAt.isAtSameMomentAs(
            DateTime.utc(2026, 12, 25),
          ),
          isTrue,
        );
      });

      test('tidak jelas lagi → waktu permintaan diperbarui', () async {
        await hapus();
        expect(penanda.current!.requestedAt.isAtSameMomentAs(jam), isTrue);
      });
    });

    test('sesi hilang sesudah konfirmasi → server tidak dipanggil', () async {
      uidAktif = null;
      expect(galat(await hapus()), isA<AuthFailure>());
      verifyNever(() => remote.callDeleteAccount());
    });
  });

  test('accountStatus meneruskan jawaban; galat → unknown', () async {
    when(
      () => remote.accountStatus(),
    ).thenAnswer((_) async => AccountStatus.deleted);
    expect(await repository.accountStatus(), AccountStatus.deleted);
    when(() => remote.accountStatus()).thenThrow(StateError('x'));
    expect(await repository.accountStatus(), AccountStatus.unknown);
  });

  group('ensureProfile', () {
    late bool Function(String uid) boleh;

    test(
      'hanya boleh menulis untuk uid yang login dan tidak ditahan',
      () async {
        when(
          () => remote.ensureProfile(mayWrite: any(named: 'mayWrite')),
        ).thenAnswer((i) async {
          boleh = i.namedArguments[#mayWrite] as bool Function(String uid);
        });
        expect((await repository.ensureProfile()).isRight(), isTrue);
        expect(boleh('u1'), isTrue);
        expect(boleh('u2'), isFalse);
        await penanda.mark('u1', DeletionStage.requested);
        expect(boleh('u1'), isFalse);
      },
    );

    test('gagal → Left', () async {
      when(
        () => remote.ensureProfile(mayWrite: any(named: 'mayWrite')),
      ).thenThrow(StateError('x'));
      expect((await repository.ensureProfile()).isLeft(), isTrue);
    });
  });
}
