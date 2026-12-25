import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dartz/dartz.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/notification/data/services/pending_token_release.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:penyintas_app/features/notification/domain/repositories/token_owner_store.dart';

class _MockRepo extends Mock implements NotificationRepository {}

class _MockPemilik extends Mock implements TokenOwnerStore {}

void main() {
  late _MockRepo repo;
  late _MockPemilik pemilik;
  late StreamController<List<ConnectivityResult>> koneksi;
  late StreamController<String?> uid;
  String? uidAktif;
  late PendingTokenRelease layanan;

  const sukses = Right<Failure, void>(null);
  const gagal = Left<Failure, void>(ServerFailure('x'));

  setUp(() {
    repo = _MockRepo();
    pemilik = _MockPemilik();
    koneksi = StreamController.broadcast(sync: true);
    uid = StreamController.broadcast(sync: true);
    uidAktif = null;
    when(() => pemilik.read()).thenAnswer((_) async => 'a');
    when(() => repo.releaseOrphanToken()).thenAnswer((_) async => sukses);
    when(() => repo.registerToken(any())).thenAnswer((_) async => sukses);
    layanan = PendingTokenRelease(
      repository: repo,
      owner: pemilik,
      connectivityChanges: koneksi.stream,
      uidChanges: uid.stream,
      currentUid: () => uidAktif,
    );
  });

  tearDown(() => layanan.dispose());

  void lepasDipanggil(int n) => n == 0
      ? verifyNever(() => repo.releaseOrphanToken())
      : verify(() => repo.releaseOrphanToken()).called(n);

  group('attempt', () {
    test('pemilik kosong → tidak ada tindakan', () async {
      when(() => pemilik.read()).thenAnswer((_) async => null);
      await layanan.attempt();
      verifyZeroInteractions(repo);
    });

    test('pemilik A, tidak ada yang login → token dilepas', () async {
      await layanan.attempt();
      lepasDipanggil(1);
      verifyNever(() => repo.registerToken(any()));
    });

    test('pemilik A, login A → tidak ada tindakan', () async {
      uidAktif = 'a';
      await layanan.attempt();
      verifyZeroInteractions(repo);
    });

    test('pemilik A, login B → B didaftarkan', () async {
      uidAktif = 'b';
      await layanan.attempt();
      verify(() => repo.registerToken('b')).called(1);
      lepasDipanggil(0);
    });

    test('pemilik gagal dibaca → dicoba lagi', () {
      fakeAsync((async) {
        var n = 0;
        when(() => pemilik.read()).thenAnswer((_) async {
          if (n++ == 0) throw StateError('rusak');
          return 'a';
        });
        layanan.attempt();
        async.flushMicrotasks();
        lepasDipanggil(0);
        async.elapse(const Duration(seconds: 5));
        lepasDipanggil(1);
      });
    });

    test('repository melempar → attempt tidak melempar', () async {
      when(() => repo.releaseOrphanToken()).thenThrow(StateError('x'));
      await expectLater(layanan.attempt(), completes);
    });
  });

  test(
    'start tanpa event koneksi apa pun → token yatim tetap dilepas',
    () async {
      layanan.start();
      await pumpEventQueue();
      lepasDipanggil(1);
    },
  );

  test('event none diabaikan; event wifi memicu pelepasan', () async {
    layanan.start();
    await pumpEventQueue();
    lepasDipanggil(1);

    koneksi.add([ConnectivityResult.none]);
    await pumpEventQueue();
    lepasDipanggil(0);

    koneksi.add([ConnectivityResult.wifi]);
    await pumpEventQueue();
    lepasDipanggil(1);
  });

  test(
    'uid menjadi null tanpa logout (sesi dicabut) → token dilepas',
    () async {
      uidAktif = 'a';
      layanan.start();
      await pumpEventQueue();
      lepasDipanggil(0);

      uid.add('a');
      await pumpEventQueue();
      lepasDipanggil(0);

      uidAktif = null;
      uid.add(null);
      await pumpEventQueue();
      lepasDipanggil(1);
    },
  );

  test('event datang selagi percobaan pertama berjalan lalu gagal → satu '
      'putaran susulan', () async {
    final pertama = Completer<Either<Failure, void>>();
    var n = 0;
    when(() => repo.releaseOrphanToken()).thenAnswer((_) {
      return n++ == 0 ? pertama.future : Future.value(sukses);
    });
    layanan.start();
    await pumpEventQueue();
    koneksi.add([ConnectivityResult.wifi]);
    await pumpEventQueue();
    expect(n, 1, reason: 'tidak boleh dua percobaan sekaligus');

    pertama.complete(gagal);
    await pumpEventQueue();
    expect(n, 2);
  });

  test('lima event beruntun → paling banyak satu putaran susulan', () async {
    final pertama = Completer<Either<Failure, void>>();
    var n = 0;
    when(() => repo.releaseOrphanToken()).thenAnswer((_) {
      return n++ == 0 ? pertama.future : Future.value(sukses);
    });
    layanan.start();
    await pumpEventQueue();
    for (var i = 0; i < 5; i++) {
      koneksi.add([ConnectivityResult.wifi]);
    }
    pertama.complete(sukses);
    await pumpEventQueue();
    expect(n, 2);
  });

  test('gagal terus → dicoba pada 5 dtk, 30 dtk, 2 mnt, lalu berhenti', () {
    fakeAsync((async) {
      when(() => repo.releaseOrphanToken()).thenAnswer((_) async => gagal);
      layanan.start();
      async.flushMicrotasks();
      lepasDipanggil(1);
      for (final jeda in const [
        Duration(seconds: 5),
        Duration(seconds: 30),
        Duration(minutes: 2),
      ]) {
        async.elapse(jeda - const Duration(milliseconds: 1));
        lepasDipanggil(0);
        async.elapse(const Duration(milliseconds: 1));
        lepasDipanggil(1);
      }
      async.elapse(const Duration(hours: 1));
      lepasDipanggil(0);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('app kembali ke depan → hitungan percobaan diulang', () {
    fakeAsync((async) {
      when(() => repo.releaseOrphanToken()).thenAnswer((_) async => gagal);
      layanan.start();
      async.elapse(const Duration(hours: 1));
      lepasDipanggil(4);

      layanan.onResumed();
      async.elapse(const Duration(seconds: 5));
      lepasDipanggil(2);
      async.elapse(const Duration(hours: 1));
      lepasDipanggil(2);
    });
  });

  test('sukses membatalkan pewaktu', () {
    fakeAsync((async) {
      when(() => repo.releaseOrphanToken()).thenAnswer((_) async => gagal);
      layanan.start();
      async.flushMicrotasks();
      when(() => repo.releaseOrphanToken()).thenAnswer((_) async => sukses);
      layanan.onResumed();
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('sesudah dispose, event dan pewaktu tidak berpengaruh', () {
    fakeAsync((async) {
      when(() => repo.releaseOrphanToken()).thenAnswer((_) async => gagal);
      layanan.start();
      async.flushMicrotasks();
      lepasDipanggil(1);
      layanan.dispose();
      expect(async.pendingTimers, isEmpty);
      koneksi.add([ConnectivityResult.wifi]);
      uid.add(null);
      layanan.onResumed();
      async.elapse(const Duration(hours: 1));
      lepasDipanggil(0);
    });
  });

  test('dispose selagi percobaan berjalan → tidak ada pewaktu baru', () {
    fakeAsync((async) {
      final pertama = Completer<Either<Failure, void>>();
      when(() => repo.releaseOrphanToken()).thenAnswer((_) => pertama.future);
      layanan.start();
      async.flushMicrotasks();
      layanan.dispose();
      pertama.complete(gagal);
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });
}
