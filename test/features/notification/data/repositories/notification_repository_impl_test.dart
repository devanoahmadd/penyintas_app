import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_local_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_remote_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/push_preference_local_datasource.dart';
import 'package:penyintas_app/features/notification/data/repositories/notification_repository_impl.dart';
import 'package:penyintas_app/features/notification/domain/repositories/token_owner_store.dart';

import '../../../../helpers/penulis.dart';

class MockLocal extends Mock implements NotificationLocalDatasource {}

class MockRemote extends Mock implements NotificationRemoteDatasource {}

class _Pemilik implements TokenOwnerStore {
  String? uid;
  Object? galatBaca;
  Object? galatTulis;

  /// Dipanggil tepat sesudah pemilik ditulis.
  void Function()? sesudahTulis;

  @override
  Future<String?> read() async {
    if (galatBaca case final g?) throw g;
    return uid;
  }

  @override
  Future<void> write(String uid) async {
    if (galatTulis case final g?) throw g;
    this.uid = uid;
    sesudahTulis?.call();
  }

  @override
  Future<void> clear() async => uid = null;
}

void main() {
  setUpAll(() => registerFallbackValue(() => true));

  late AppDatabase db;
  late MockLocal local;
  late MockRemote remote;
  late NotificationRepositoryImpl repo;
  late _Pemilik pemilik;
  String? uidAktif;
  late Set<String> ditahan;

  const tUid = 'uid-1';
  const tToken = 'tok-1';

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final auth = authDengan(tUid);
    local = MockLocal();
    remote = MockRemote();
    pemilik = _Pemilik();
    uidAktif = tUid;
    ditahan = {};
    repo = NotificationRepositoryImpl(
      local: local,
      remote: remote,
      owner: pemilik,
      currentUid: () => uidAktif,
      isHeld: (uid) => ditahan.contains(uid),
      waitLimit: const Duration(milliseconds: 200),
      push: PushPreferenceLocalDatasourceImpl(db),
      outbox: penulis(db, auth),
      session: SessionGuard(db: db, auth: auth),
      pushReadLimit: const Duration(milliseconds: 200),
    );
  });
  tearDown(() => db.close());

  group('registerToken', () {
    test('token ada → remote.registerToken dipanggil, Right(null)', () async {
      when(() => remote.getFcmToken()).thenAnswer((_) async => tToken);
      when(
        () => remote.registerToken(
          tUid,
          tToken,
          stillValid: any(named: 'stillValid'),
        ),
      ).thenAnswer((_) async {});

      final result = await repo.registerToken(tUid);

      expect(result, const Right<Failure, void>(null));
      verify(
        () => remote.registerToken(
          tUid,
          tToken,
          stillValid: any(named: 'stillValid'),
        ),
      ).called(1);
    });

    test(
      'token null → no-op Right(null), registerToken TIDAK dipanggil',
      () async {
        when(() => remote.getFcmToken()).thenAnswer((_) async => null);

        final result = await repo.registerToken(tUid);

        expect(result, const Right<Failure, void>(null));
        verifyNever(
          () => remote.registerToken(
            any(),
            any(),
            stillValid: any(named: 'stillValid'),
          ),
        );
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

  group('sakelar notifikasi', () {
    Future<List<SyncQueueData>> antrean() => db.select(db.syncQueue).get();
    Future<bool?> tersimpan() => PushPreferenceLocalDatasourceImpl(db).read();
    Future<void> kosongkanAntrean() => db.delete(db.syncQueue).go();
    void server(Future<bool> Function() jawab) =>
        when(() => remote.getPushEnabled(tUid)).thenAnswer((_) => jawab());

    test('matikan → Right tanpa menunggu server, lokal false, item antrean '
        'ada', () async {
      expect(await repo.setPushEnabled(tUid, false), const Right(null));
      expect(await tersimpan(), isFalse);
      final q = (await antrean()).single;
      expect(
        (q.operation, q.collectionPath),
        (SyncOperation.update, 'users/$tUid/settings/notifications'),
      );
      final isi = jsonDecode(q.data) as Map<String, dynamic>;
      expect(isi['pushEnabled'], isFalse);
      expect(isi['updatedAt'], isA<int>());
      verifyZeroInteractions(remote);
    });

    test('baca selagi masih antre, server true → false', () async {
      server(() async => true);
      await repo.setPushEnabled(tUid, false);
      expect(
        await repo.getPushEnabled(tUid),
        const Right<Failure, bool>(false),
      );
      expect(await tersimpan(), isFalse);
    });

    test('baca tanpa antrean, server false → false dan tersalin ke '
        'lokal', () async {
      server(() async => false);
      expect(
        await repo.getPushEnabled(tUid),
        const Right<Failure, bool>(false),
      );
      expect(await tersimpan(), isFalse);
    });

    test('server gagal atau macet → nilai lokal; belum pernah ada → '
        'true', () async {
      for (final jawab in <Future<bool> Function()>[
        () async => throw StateError('offline'),
        () => Completer<bool>().future,
      ]) {
        server(jawab);
        await db.delete(db.localMeta).go();
        expect(
          await repo.getPushEnabled(tUid),
          const Right<Failure, bool>(true),
        );
        await PushPreferenceLocalDatasourceImpl(db).write(false);
        expect(
          await repo.getPushEnabled(tUid),
          const Right<Failure, bool>(false),
        );
      }
    });

    for (final (nama, terkirim) in [
      ('diubah selagi server menjawab', false),
      ('diubah DAN terkirim selagi server menjawab (antrean kosong)', true),
    ]) {
      test('$nama → lokal tidak tertimpa, yang dikembalikan nilai '
          'baru', () async {
        final jawaban = Completer<bool>();
        server(() => jawaban.future);
        final baca = repo.getPushEnabled(tUid);
        await pumpEventQueue();
        await repo.setPushEnabled(tUid, false);
        if (terkirim) await kosongkanAntrean();
        jawaban.complete(true);
        expect(await baca, const Right<Failure, bool>(false));
        expect(await tersimpan(), isFalse);
      });
    }

    test('sesi berganti selagi server menjawab → tidak disalin', () async {
      final jawaban = Completer<bool>();
      server(() => jawaban.future);
      final baca = repo.getPushEnabled(tUid);
      await pumpEventQueue();
      await db.clearAllLocalData();
      jawaban.complete(false);
      expect(await baca, const Right<Failure, bool>(true));
      expect(await tersimpan(), isNull);
    });

    test('uid bukan yang sedang login → tidak ada yang tersimpan', () async {
      final hasil = await repo.setPushEnabled('uid-lain', false);
      expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
      expect(await tersimpan(), isNull);
      expect(await antrean(), isEmpty);
    });

    test('logout menghapus nilai lokal', () async {
      await repo.setPushEnabled(tUid, false);
      await db.clearAllLocalData();
      expect(await tersimpan(), isNull);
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
      when(
        () => remote.registerToken(
          any(),
          any(),
          stillValid: any(named: 'stillValid'),
        ),
      ).thenAnswer((_) async {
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
      uidAktif = 'baru-uid';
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
      verifyNever(
        () => remote.registerToken(
          any(),
          any(),
          stillValid: any(named: 'stillValid'),
        ),
      );

      hapus.complete();
      await Future.wait([lepas, daftar]);
      verify(
        () => remote.registerToken(
          'baru-uid',
          'baru',
          stillValid: any(named: 'stillValid'),
        ),
      ).called(1);
    });

    test('register selagi unregister masih mengambil nilai token → tetap '
        'menunggu', () async {
      uidAktif = 'baru-uid';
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
      verify(
        () => remote.registerToken(
          'baru-uid',
          'baru',
          stillValid: any(named: 'stillValid'),
        ),
      ).called(1);
    });

    test('register tidak menunggu penghapusan dokumen yang macet', () async {
      uidAktif = 'baru-uid';
      when(
        () => remote.unregisterToken(any(), any()),
      ).thenAnswer((_) => Completer<void>().future);
      unawaited(repo.unregisterToken('lama-uid'));
      await repo.registerToken('baru-uid').timeout(const Duration(seconds: 2));
      verify(
        () => remote.registerToken(
          'baru-uid',
          tToken,
          stillValid: any(named: 'stillValid'),
        ),
      ).called(1);
    });

    test('pemilik A, login B → hapus token dulu, baru daftar B', () async {
      pemilik.uid = 'a';
      uidAktif = 'b';
      expect((await repo.registerToken('b')).isRight(), isTrue);
      expect(urutan, ['hapus-token', 'ambil', 'daftar']);
      expect(pemilik.uid, 'b');
    });

    test('pemilik A, login B, hapus gagal → Left, tidak mendaftar, pemilik '
        'tetap A', () async {
      pemilik.uid = 'a';
      uidAktif = 'b';
      when(() => remote.deleteToken()).thenThrow(Exception('offline'));
      expect((await repo.registerToken('b')).isLeft(), isTrue);
      expect(urutan, isEmpty);
      expect(pemilik.uid, 'a');
    });

    test('pemilik A, login A → token tidak dihapus', () async {
      pemilik.uid = 'a';
      uidAktif = 'a';
      await repo.registerToken('a');
      expect(urutan, ['ambil', 'daftar']);
    });

    test('pemilik ditulis sebelum token diambil dan didaftarkan', () async {
      final saat = <String?>[];
      when(() => remote.getFcmToken()).thenAnswer((_) async {
        saat.add(pemilik.uid);
        return tToken;
      });
      when(
        () => remote.registerToken(
          any(),
          any(),
          stillValid: any(named: 'stillValid'),
        ),
      ).thenAnswer((_) async {
        saat.add(pemilik.uid);
      });
      await repo.registerToken(tUid);
      expect(saat, [tUid, tUid]);
    });

    test(
      'membaca atau menulis pemilik gagal → Left, tidak mendaftar',
      () async {
        pemilik.galatBaca = StateError('rusak');
        expect((await repo.registerToken(tUid)).isLeft(), isTrue);
        pemilik
          ..galatBaca = null
          ..galatTulis = StateError('rusak');
        expect((await repo.registerToken(tUid)).isLeft(), isTrue);
        expect(urutan, isEmpty);
      },
    );

    test('unregister sukses → pemilik kosong', () async {
      pemilik.uid = tUid;
      await repo.unregisterToken(tUid);
      expect(pemilik.uid, isNull);
    });

    test('unregister gagal → pemilik tetap', () async {
      pemilik.uid = tUid;
      when(() => remote.deleteToken()).thenThrow(Exception('offline'));
      await repo.unregisterToken(tUid);
      expect(pemilik.uid, tUid);
    });

    test('hapus dokumen macet → pemilik tetap dikosongkan', () async {
      pemilik.uid = tUid;
      when(
        () => remote.unregisterToken(any(), any()),
      ).thenAnswer((_) => Completer<void>().future);
      unawaited(repo.unregisterToken(tUid));
      await pumpEventQueue();
      expect(pemilik.uid, isNull);
    });

    test('hapus token selesai sesudah pemanggil berhenti menunggu → pemilik '
        'tetap dikosongkan', () async {
      pemilik.uid = tUid;
      final hapus = Completer<void>();
      when(() => remote.deleteToken()).thenAnswer((_) => hapus.future);
      expect((await repo.unregisterToken(tUid)).isLeft(), isTrue);
      expect(pemilik.uid, tUid);

      hapus.complete();
      await pumpEventQueue();
      expect(pemilik.uid, isNull);
    });

    test('hapus token menggantung → registerToken selesai Left dalam '
        'waitLimit, tanpa penghapusan kedua', () async {
      pemilik.uid = 'a';
      uidAktif = 'b';
      when(
        () => remote.deleteToken(),
      ).thenAnswer((_) => Completer<void>().future);
      for (var i = 0; i < 2; i++) {
        final hasil = await repo
            .registerToken('b')
            .timeout(const Duration(milliseconds: 350));
        expect(hasil.isLeft(), isTrue);
      }
      verify(() => remote.deleteToken()).called(1);
      expect(urutan, isEmpty);
    });

    test('logout diulang selagi hapus token menggantung → penghapusan yang '
        'sama dipakai', () async {
      pemilik.uid = tUid;
      when(
        () => remote.deleteToken(),
      ).thenAnswer((_) => Completer<void>().future);
      await repo.unregisterToken(tUid);
      await repo.unregisterToken(tUid);
      verify(() => remote.deleteToken()).called(1);
    });

    test('ambil token menggantung → Left dalam waitLimit; nilai yang datang '
        'terlambat tidak didaftarkan', () async {
      final ambil = Completer<String?>();
      when(() => remote.getFcmToken()).thenAnswer((_) => ambil.future);
      final hasil = await repo
          .registerToken(tUid)
          .timeout(const Duration(seconds: 2));
      expect(hasil.isLeft(), isTrue);
      ambil.complete(tToken);
      await pumpEventQueue();
      expect(urutan, isEmpty);
    });

    test('logout mulai selagi registerToken menunggu → tidak mengambil dan '
        'tidak mendaftar', () async {
      pemilik.uid = tUid;
      Future<void>? lepas;
      pemilik.sesudahTulis = () => lepas ??= repo.unregisterToken(tUid);
      final hasil = await repo.registerToken(tUid);
      await lepas;
      expect(hasil.isRight(), isTrue);
      // Satu-satunya 'ambil' milik logout sendiri.
      expect(urutan, ['ambil', 'hapus-token', 'hapus-dokumen']);
    });

    test('logout mulai sesudah token diambil, sebelum ditulis → tidak '
        'mendaftar', () async {
      Future<void>? lepas;
      when(() => remote.getFcmToken()).thenAnswer((_) async {
        lepas ??= repo.unregisterToken(tUid);
        return tToken;
      });
      await repo.registerToken(tUid);
      await lepas;
      expect(urutan, isNot(contains('daftar')));
    });

    test('uid berganti selagi menunggu → tidak mendaftar', () async {
      when(() => remote.getFcmToken()).thenAnswer((_) async {
        uidAktif = 'b';
        return tToken;
      });
      expect((await repo.registerToken(tUid)).isRight(), isTrue);
      expect(urutan, isEmpty);
    });

    test(
      'uid sudah berganti sebelum giliran → pemilik tidak ditulis',
      () async {
        uidAktif = 'b';
        expect((await repo.registerToken(tUid)).isRight(), isTrue);
        expect(pemilik.uid, isNull);
        expect(urutan, isEmpty);
      },
    );

    test('akun ditahan → tidak mendaftar', () async {
      ditahan.add(tUid);
      expect((await repo.registerToken(tUid)).isRight(), isTrue);
      expect(urutan, isEmpty);
    });

    test('Firestore macet saat mendaftar → unregisterToken tetap selesai, '
        'pendaftaran Left', () async {
      when(
        () => remote.registerToken(
          any(),
          any(),
          stillValid: any(named: 'stillValid'),
        ),
      ).thenAnswer((_) => Completer<void>().future);
      final daftar = repo.registerToken(tUid);
      await pumpEventQueue();
      await repo
          .unregisterToken(tUid)
          .timeout(const Duration(milliseconds: 100));
      expect(pemilik.uid, isNull);
      expect(
        (await daftar.timeout(const Duration(seconds: 2))).isLeft(),
        isTrue,
      );
    });

    test('releaseOrphanToken: pemilik ada, tidak ada yang login → token '
        'dihapus, pemilik kosong', () async {
      pemilik.uid = 'a';
      uidAktif = null;
      expect((await repo.releaseOrphanToken()).isRight(), isTrue);
      expect(urutan, ['hapus-token']);
      expect(pemilik.uid, isNull);
    });

    test('releaseOrphanToken: pemilik kosong → FCM tidak disentuh', () async {
      uidAktif = null;
      expect((await repo.releaseOrphanToken()).isRight(), isTrue);
      expect(urutan, isEmpty);
    });

    test('releaseOrphanToken: ada yang login → FCM tidak disentuh', () async {
      pemilik.uid = 'a';
      uidAktif = 'b';
      expect((await repo.releaseOrphanToken()).isRight(), isTrue);
      expect(urutan, isEmpty);
      expect(pemilik.uid, 'a');
    });

    test('releaseOrphanToken gagal → Left, pemilik tetap', () async {
      pemilik.uid = 'a';
      uidAktif = null;
      when(() => remote.deleteToken()).thenThrow(Exception('offline'));
      expect((await repo.releaseOrphanToken()).isLeft(), isTrue);
      expect(pemilik.uid, 'a');
    });

    test(
      'releaseOrphanToken dua kali bersamaan → deleteToken sekali',
      () async {
        pemilik.uid = 'a';
        uidAktif = null;
        final hapus = Completer<void>();
        when(() => remote.deleteToken()).thenAnswer((_) => hapus.future);
        final dua = Future.wait([
          repo.releaseOrphanToken(),
          repo.releaseOrphanToken(),
        ]);
        await pumpEventQueue();
        hapus.complete();
        expect((await dua).every((e) => e.isRight()), isTrue);
        verify(() => remote.deleteToken()).called(1);
      },
    );
  });

  test('cek sah yang diteruskan ke datasource gugur begitu logout '
      'dimulai', () async {
    late bool Function() sah;
    when(() => remote.getFcmToken()).thenAnswer((_) async => tToken);
    when(
      () => remote.registerToken(
        any(),
        any(),
        stillValid: any(named: 'stillValid'),
      ),
    ).thenAnswer((i) async {
      sah = i.namedArguments[#stillValid] as bool Function();
    });
    await repo.registerToken(tUid);
    expect(sah(), isTrue);
    await repo.unregisterToken(tUid);
    expect(sah(), isFalse);
  });
}
