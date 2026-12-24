import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_local_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_remote_datasource.dart';
import 'package:penyintas_app/features/notification/data/repositories/notification_repository_impl.dart';

class MockLocal extends Mock implements NotificationLocalDatasource {}

class MockRemote extends Mock implements NotificationRemoteDatasource {}

void main() {
  late MockLocal local;
  late MockRemote remote;
  late NotificationRepositoryImpl repo;

  const tUid = 'uid-1';
  const tToken = 'tok-1';

  setUp(() {
    local = MockLocal();
    remote = MockRemote();
    repo = NotificationRepositoryImpl(local: local, remote: remote);
  });

  group('registerToken', () {
    test('token ada → remote.registerToken dipanggil, Right(null)', () async {
      when(() => remote.getFcmToken()).thenAnswer((_) async => tToken);
      when(() => remote.registerToken(tUid, tToken)).thenAnswer((_) async {});

      final result = await repo.registerToken(tUid);

      expect(result, const Right<Failure, void>(null));
      verify(() => remote.registerToken(tUid, tToken)).called(1);
    });

    test(
      'token null → no-op Right(null), registerToken TIDAK dipanggil',
      () async {
        when(() => remote.getFcmToken()).thenAnswer((_) async => null);

        final result = await repo.registerToken(tUid);

        expect(result, const Right<Failure, void>(null));
        verifyNever(() => remote.registerToken(any(), any()));
      },
    );
  });

  group('unregisterToken', () {
    test('token ada → unregisterToken + deleteToken dipanggil', () async {
      when(() => remote.getFcmToken()).thenAnswer((_) async => tToken);
      when(() => remote.unregisterToken(tUid, tToken)).thenAnswer((_) async {});
      when(() => remote.deleteToken()).thenAnswer((_) async {});

      final result = await repo.unregisterToken(tUid);

      expect(result, const Right<Failure, void>(null));
      verify(() => remote.unregisterToken(tUid, tToken)).called(1);
      verify(() => remote.deleteToken()).called(1);
    });

    test(
      'token null → deleteToken TETAP dipanggil, unregisterToken(datasource) TIDAK dipanggil',
      () async {
        when(() => remote.getFcmToken()).thenAnswer((_) async => null);
        when(() => remote.deleteToken()).thenAnswer((_) async {});

        final result = await repo.unregisterToken(tUid);

        expect(result, const Right<Failure, void>(null));
        verify(() => remote.deleteToken()).called(1);
        verifyNever(() => remote.unregisterToken(any(), any()));
      },
    );
  });

  group('getPushEnabled', () {
    test('pass-through Right(bool)', () async {
      when(() => remote.getPushEnabled(tUid)).thenAnswer((_) async => false);
      expect(
        await repo.getPushEnabled(tUid),
        const Right<Failure, bool>(false),
      );
    });
  });

  group('setPushEnabled', () {
    test('error → Left(ServerFailure)', () async {
      when(
        () => remote.setPushEnabled(tUid, true),
      ).thenThrow(Exception('boom'));
      final result = await repo.setPushEnabled(tUid, true);
      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, isA<ServerFailure>()),
        (_) => fail('harus Left(ServerFailure)'),
      );
    });
  });

  group('cancelAllScheduled', () {
    // Dipanggil saat sesi berakhir (logout / hapus akun). Notifikasi hidup di
    // penjadwal OS, di luar jangkauan wipe database — tanpa penyapuan ini,
    // pengingat tagihan akun lama tetap berbunyi di device untuk akun baru.
    test('menyapu seluruh notifikasi terjadwal, Right(null)', () async {
      when(() => local.cancelAllScheduled()).thenAnswer((_) async {});

      final result = await repo.cancelAllScheduled();

      expect(result, const Right<Failure, void>(null));
      verify(() => local.cancelAllScheduled()).called(1);
    });

    test('datasource melempar → Left(CacheFailure)', () async {
      when(
        () => local.cancelAllScheduled(),
      ).thenThrow(Exception('plugin mati'));

      final result = await repo.cancelAllScheduled();

      expect(result.isLeft(), isTrue);
    });
  });

  group('pelepasan token', () {
    late List<String> urutan;

    setUp(() {
      urutan = [];
      when(() => remote.getFcmToken()).thenAnswer((_) async {
        urutan.add('ambil');
        return tToken;
      });
      when(() => remote.deleteToken()).thenAnswer((_) async {
        urutan.add('hapus-token');
      });
      when(() => remote.unregisterToken(any(), any())).thenAnswer((_) async {
        urutan.add('hapus-dokumen');
      });
      when(() => remote.registerToken(any(), any())).thenAnswer((_) async {
        urutan.add('daftar');
      });
    });

    // Token perangkat yang mati sudah cukup untuk menghentikan notifikasi akun
    // lama. Dokumennya bergantung pada Firestore, yang bisa macet.
    test('token perangkat dihapus sebelum dokumennya', () async {
      expect((await repo.unregisterToken(tUid)).isRight(), isTrue);
      expect(urutan, ['ambil', 'hapus-token', 'hapus-dokumen']);
    });

    test('hapus token perangkat gagal → dokumen tetap dihapus, Left', () async {
      when(() => remote.deleteToken()).thenThrow(Exception('offline'));
      expect((await repo.unregisterToken(tUid)).isLeft(), isTrue);
      expect(urutan, ['ambil', 'hapus-dokumen']);
    });

    test(
      'mengambil nilai token gagal → token perangkat tetap dihapus',
      () async {
        when(() => remote.getFcmToken()).thenThrow(Exception('x'));
        expect((await repo.unregisterToken(tUid)).isLeft(), isTrue);
        expect(urutan, ['hapus-token']);
      },
    );

    test('register selagi hapus token perangkat berjalan → menunggu, lalu '
        'mendaftarkan token baru', () async {
      final hapus = Completer<void>();
      var token = 'lama';
      when(() => remote.getFcmToken()).thenAnswer((_) async => token);
      when(() => remote.deleteToken()).thenAnswer((_) async {
        await hapus.future;
        token = 'baru';
      });
      final lepas = repo.unregisterToken('lama-uid');
      await pumpEventQueue();
      final daftar = repo.registerToken('baru-uid');
      await pumpEventQueue();
      verifyNever(() => remote.registerToken(any(), any()));

      hapus.complete();
      await Future.wait([lepas, daftar]);
      verify(() => remote.registerToken('baru-uid', 'baru')).called(1);
    });

    test('register selagi unregister masih mengambil nilai token → tetap '
        'menunggu', () async {
      final ambil = Completer<String?>();
      var n = 0;
      when(() => remote.getFcmToken()).thenAnswer((_) {
        urutan.add('ambil');
        return n++ == 0 ? ambil.future : Future.value('baru');
      });
      final lepas = repo.unregisterToken('lama-uid');
      final daftar = repo.registerToken('baru-uid');
      await pumpEventQueue();
      expect(urutan, ['ambil'], reason: 'register belum boleh mengambil token');

      ambil.complete('lama');
      await Future.wait([lepas, daftar]);
      expect(urutan.indexOf('hapus-token'), lessThan(urutan.indexOf('daftar')));
      verify(() => remote.registerToken('baru-uid', 'baru')).called(1);
    });

    test('register tidak menunggu penghapusan dokumen yang macet', () async {
      when(
        () => remote.unregisterToken(any(), any()),
      ).thenAnswer((_) => Completer<void>().future);
      unawaited(repo.unregisterToken('lama-uid'));
      await repo.registerToken('baru-uid').timeout(const Duration(seconds: 2));
      verify(() => remote.registerToken('baru-uid', tToken)).called(1);
    });
  });
}
