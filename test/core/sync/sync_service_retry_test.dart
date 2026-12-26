import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';

class _Net extends Mock implements NetworkInfo {}

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Fs extends Mock implements FirebaseFirestore {}

FirebaseException galat(String kode) =>
    FirebaseException(plugin: 'cloud_firestore', code: kode);

void main() {
  late FakeAsync jam;
  late AppDatabase db;
  late _Net net;
  late _Auth auth;
  late SyncService service;
  late StreamController<bool> koneksi;
  late StreamController<User?> sesi;
  late _User user;
  late List<Object> dicatat;
  late Future<void> Function(SyncQueueData) jawab;
  late bool ditahan;

  void uji(void Function(FakeAsync async, List<String> kirim) body) {
    fakeAsync((async) {
      jam = async;
      final kirim = <String>[];
      db = AppDatabase(NativeDatabase.memory());
      net = _Net();
      auth = _Auth();
      user = _User();
      koneksi = StreamController<bool>();
      sesi = StreamController<User?>();
      dicatat = [];
      ditahan = false;
      jawab = (_) async {};
      when(() => user.uid).thenReturn('u1');
      when(() => auth.currentUser).thenReturn(user);
      when(() => auth.authStateChanges()).thenAnswer((_) => sesi.stream);
      when(() => net.isConnected).thenAnswer((_) async => true);
      when(() => net.onConnectivityChanged).thenAnswer((_) => koneksi.stream);
      service = SyncService(
        db: db,
        networkInfo: net,
        auth: auth,
        firestore: _Fs(),
        dispatchFn: (i, _) {
          kirim.add(i.itemId);
          return jawab(i);
        },
        recordError: (e, _) => dicatat.add(e),
        isHeld: (_) => ditahan,
        elapsed: () => async.elapsed,
      );
      body(async, kirim);
      service.dispose();
      unawaited(db.close());
      async.flushMicrotasks();
    });
  }

  void antre(String id, String path) {
    unawaited(
      db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              itemId: id,
              collectionPath: path,
              data: '{}',
              operation: SyncOperation.create,
              createdAt: DateTime(2026, 9, 3),
            ),
          ),
    );
    jam.flushMicrotasks();
  }

  void flush({bool manual = false}) {
    unawaited(service.requestFlush(manual: manual));
    jam.flushMicrotasks();
  }

  void detik(int n) => jam.elapse(Duration(seconds: n));
  int jeda() => jam.pendingTimers.single.duration.inSeconds;
  Never tolak(String kode) => throw galat(kode);

  test('retryDelay', () {
    expect(
      [for (var i = 0; i < 4; i++) SyncService.retryDelay(i).inSeconds],
      [5, 15, 45, 135],
    );
    for (final i in [5, 6, 50, 1000]) {
      expect(SyncService.retryDelay(i), const Duration(minutes: 15));
    }
  });

  test('unavailable → dicoba lagi sesudah 5 detik, lalu 15 detik', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('unavailable');
      flush();
      expect(kirim, hasLength(1));
      detik(4);
      expect(kirim, hasLength(1));
      detik(1);
      expect(kirim, hasLength(2));
      detik(14);
      expect(kirim, hasLength(2));
      detik(1);
      expect(kirim, hasLength(3));
    });
  });

  test('sukses → jeda kembali ke awal', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      antre('b', 'users/u1/goals/b');
      jawab = (_) async => tolak('unavailable');
      flush();
      detik(5); // jeda berikutnya 15 detik
      // Putaran dari timer, bukan pemicu langsung: hanya suksesnya 'a' yang
      // bisa mengembalikan jeda.
      jawab = (i) async {
        if (i.itemId == 'b') tolak('unavailable');
      };
      detik(15);
      expect(jeda(), 5);
    });
  });

  test('pemicu langsung → jeda kembali ke awal', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('unavailable');
      flush();
      detik(5);
      expect(jeda(), 15);
      flush();
      expect(jeda(), 5);
    });
  });

  test('antrean kosong → tidak ada timer', () {
    uji((async, kirim) {
      flush();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('hanya item akun lain → tidak ada timer', () {
    uji((async, kirim) {
      antre('a', 'users/u2/goals/a');
      flush();
      expect(kirim, isEmpty);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('tanpa koneksi → tidak ada timer; koneksi kembali → dikirim', () {
    uji((async, kirim) {
      service.start();
      async.flushMicrotasks();
      when(() => net.isConnected).thenAnswer((_) async => false);
      antre('a', 'users/u1/goals/a');
      flush();
      expect(async.pendingTimers, isEmpty);
      when(() => net.isConnected).thenAnswer((_) async => true);
      koneksi.add(true);
      async.flushMicrotasks();
      expect(kirim, ['a']);
    });
  });

  test('gagal memeriksa koneksi → dicoba lagi, dicatat sekali', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      when(
        () => net.isConnected,
      ).thenAnswer((_) => Future<bool>.error(Exception('x')));
      flush();
      expect(jeda(), 5);
      detik(5);
      expect(jeda(), 15);
      expect(dicatat, hasLength(1));
      when(() => net.isConnected).thenAnswer((_) async => true);
      detik(15);
      expect(kirim, ['a']);
    });
  });

  test('hanya tersisa path yang ditolak → tidak ada putaran sebelum jedanya, '
      'lalu membesar', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('permission-denied');
      flush();
      expect(kirim, hasLength(1));
      expect(jeda(), 5);
      detik(5);
      expect(kirim, hasLength(2));
      expect(jeda(), 15);
      detik(15);
      expect(kirim, hasLength(3));
      expect(jeda(), 45);
    });
  });

  test('path ditolak: tulisan baru tidak memendekkan jeda path itu', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('permission-denied');
      flush();
      detik(5); // path menunggu 15 detik
      flush(); // jeda umum kembali ke awal, jeda path tidak
      expect(jeda(), 15);
      expect(kirim, hasLength(2));
    });
  });

  test('dua path ditolak → timer mengikuti jeda terdekat', () {
    uji((async, kirim) {
      jawab = (_) async => tolak('permission-denied');
      antre('a', 'users/u1/goals/a');
      flush();
      detik(5); // a: 15 detik lagi
      antre('b', 'users/u1/goals/b');
      flush();
      expect(jeda(), 5);
      detik(5);
      expect(kirim, ['a', 'a', 'b', 'b']);
    });
  });

  test('path ditolak: tulisan baru di path lain tidak mengirim ulang path '
      'itu', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      jawab = (i) async {
        if (i.itemId == 'a') tolak('permission-denied');
      };
      flush();
      antre('b', 'users/u1/goals/b');
      flush();
      expect(kirim, ['a', 'b']);
    });
  });

  test('path ditolak: manual langsung mencoba lagi', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('permission-denied');
      flush();
      flush(manual: true);
      expect(kirim, ['a', 'a']);
    });
  });

  test('path ditolak: login langsung mencoba lagi', () {
    uji((async, kirim) {
      service.start();
      async.flushMicrotasks();
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('permission-denied');
      flush();
      sesi.add(user);
      async.flushMicrotasks();
      expect(kirim, ['a', 'a']);
    });
  });

  test('path ditolak lalu berhasil → jedanya mulai dari awal lagi', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('permission-denied');
      flush();
      jawab = (_) async {};
      detik(5);
      antre('a', 'users/u1/goals/a');
      jawab = (_) async => tolak('permission-denied');
      flush();
      expect(jeda(), 5);
    });
  });

  test('ditolak SESUDAH timeout → dicatat sekali, path ditahan, tidak langsung '
      'dikirim ulang', () {
    uji((async, kirim) {
      final c = Completer<void>();
      jawab = (_) => c.future;
      antre('a', 'users/u1/goals/a');
      flush();
      detik(30); // dispatchTimeout habis
      dicatat.clear();
      c.completeError(galat('permission-denied'));
      async.flushMicrotasks();
      expect(kirim, hasLength(1));
      expect(dicatat, hasLength(1));
      expect(async.pendingTimers, hasLength(1));
      detik(4);
      expect(kirim, hasLength(1));
      detik(1);
      expect(kirim, hasLength(2));
    });
  });

  test(
    'ditolak sesudah timeout → timer lama diganti, tanpa putaran sia-sia',
    () {
      uji((async, kirim) {
        final c = Completer<void>();
        jawab = (_) => c.future;
        antre('a', 'users/u1/goals/a');
        flush();
        detik(32); // timeout di detik 30, timer lama menyala di detik 35
        c.completeError(galat('permission-denied'));
        async.flushMicrotasks();
        detik(4); // detik 36: path baru boleh dicoba di detik 37
        verify(() => net.isConnected).called(1);
        detik(1);
        expect(kirim, hasLength(2));
      });
    },
  );

  for (final cara in ['tersegel', 'ditahan']) {
    test('$cara selagi masih login → timer tetap ada, terkirim sesudah '
        'dibuka', () {
      uji((async, kirim) {
        void tutup(bool nilai) =>
            cara == 'tersegel' ? db.sessionSealed = nilai : ditahan = nilai;
        antre('a', 'users/u1/goals/a');
        tutup(true);
        flush();
        expect(kirim, isEmpty);
        expect(async.pendingTimers, hasLength(1));
        tutup(false);
        detik(5);
        expect(kirim, ['a']);
      });
    });
  }

  test('onResumed saat ada item → satu putaran', () {
    uji((async, kirim) {
      antre('a', 'users/u1/goals/a');
      service.onResumed();
      async.flushMicrotasks();
      expect(kirim, ['a']);
    });
  });

  test('koneksi naik turun 5 kali cepat → satu kiriman', () {
    uji((async, kirim) {
      final c = Completer<void>();
      jawab = (_) => c.future;
      service.start();
      antre('a', 'users/u1/goals/a');
      for (var i = 0; i < 5; i++) {
        koneksi
          ..add(false)
          ..add(true);
      }
      async.flushMicrotasks();
      c.complete();
      async.flushMicrotasks();
      expect(kirim, ['a']);
    });
  });

  for (final akhir in ['dispose', 'logout']) {
    test('$akhir selagi timer menunggu → tidak ada kiriman', () {
      uji((async, kirim) {
        antre('a', 'users/u1/goals/a');
        jawab = (_) async => tolak('unavailable');
        flush();
        kirim.clear();
        akhir == 'dispose'
            ? service.dispose()
            : when(() => auth.currentUser).thenReturn(null);
        detik(3600);
        expect(kirim, isEmpty);
        expect(async.pendingTimers, isEmpty);
      });
    });
  }

  test('dispose selagi putaran berjalan → tidak ada timer', () {
    uji((async, kirim) {
      final c = Completer<void>();
      jawab = (_) => c.future;
      antre('a', 'users/u1/goals/a');
      flush();
      service.dispose();
      c.completeError(galat('unavailable'));
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });
}
