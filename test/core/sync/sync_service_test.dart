import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';

import '../../helpers/antrean.dart';

class MockNetworkInfo extends Mock implements NetworkInfo {}

class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockFirebaseFirestore extends Mock implements FirebaseFirestore {}

class MockFirebaseUser extends Mock implements User {}

AppDatabase openTestDb() => AppDatabase(NativeDatabase.memory());

class _GalatBocor implements Exception {
  @override
  String toString() => 'SqliteException: parameters: Budi';
}

void main() {
  late AppDatabase db;
  late MockNetworkInfo mockNetwork;
  late MockFirebaseAuth mockAuth;
  late MockFirebaseFirestore mockFirestore;
  late MockFirebaseUser mockUser;

  // Jumlah kali dispatchFn dipanggil
  int dispatchCallCount = 0;
  // Apakah dispatchFn harus throw
  bool dispatchShouldFail = false;

  Future<void> fakeDispatch(SyncQueueData item, FirebaseFirestore fs) async {
    dispatchCallCount++;
    if (dispatchShouldFail) throw Exception('dispatch error');
  }

  setUp(() {
    db = openTestDb();
    mockNetwork = MockNetworkInfo();
    mockAuth = MockFirebaseAuth();
    mockFirestore = MockFirebaseFirestore();
    mockUser = MockFirebaseUser();
    dispatchCallCount = 0;
    dispatchShouldFail = false;

    when(() => mockAuth.currentUser).thenReturn(mockUser);
    when(() => mockUser.uid).thenReturn('uid-test');
    when(() => mockNetwork.isConnected).thenAnswer((_) async => false);
    when(
      () => mockNetwork.onConnectivityChanged,
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => mockAuth.authStateChanges(),
    ).thenAnswer((_) => const Stream.empty());
  });

  tearDown(() => db.close());

  SyncService buildService() => SyncService(
    db: db,
    networkInfo: mockNetwork,
    auth: mockAuth,
    firestore: mockFirestore,
    dispatchFn: fakeDispatch,
  );

  Future<void> insertQueueItem({
    String itemId = 'item-1',
    String path = 'users/uid-test/transactions/item-1',
    SyncOperation op = SyncOperation.create,
  }) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          itemId: itemId,
          collectionPath: path,
          data: '{"id":"$itemId"}',
          operation: op,
          createdAt: DateTime.now(),
        ),
      );

  group('_processQueue', () {
    test('dispatch berhasil → item dihapus dari queue', () async {
      await insertQueueItem();
      when(() => mockNetwork.isConnected).thenAnswer((_) async => true);

      final service = buildService()..start();
      await Future.delayed(const Duration(milliseconds: 50));
      service.dispose();

      expect(dispatchCallCount, 1);
      final remaining = await db.select(db.syncQueue).get();
      expect(remaining, isEmpty);
    });

    test('dispatch gagal → item tetap di queue (retry berikutnya)', () async {
      await insertQueueItem();
      dispatchShouldFail = true;
      when(() => mockNetwork.isConnected).thenAnswer((_) async => true);

      final service = buildService()..start();
      await Future.delayed(const Duration(milliseconds: 50));
      service.dispose();

      expect(dispatchCallCount, 1);
      final remaining = await db.select(db.syncQueue).get();
      expect(remaining.length, 1);
    });

    test('user tidak login → queue tidak diproses', () async {
      await insertQueueItem();
      when(() => mockAuth.currentUser).thenReturn(null);
      when(() => mockNetwork.isConnected).thenAnswer((_) async => true);

      final service = buildService()..start();
      await Future.delayed(const Duration(milliseconds: 50));
      service.dispose();

      expect(dispatchCallCount, 0);
      final remaining = await db.select(db.syncQueue).get();
      expect(remaining.length, 1);
    });

    test(
      'T8.16 · K2b: item diproses sesuai urutan id (urutan sisip), BUKAN createdAt '
      '— jam device yang dimundurkan tak boleh membuat item baru terkirim duluan',
      () async {
        final dispatched = <String>[];
        Future<void> orderedDispatch(
          SyncQueueData item,
          FirebaseFirestore _,
        ) async {
          dispatched.add(item.itemId);
        }

        final t1 = DateTime.now().subtract(const Duration(minutes: 1));
        final t2 = DateTime.now();
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                itemId: 'second',
                collectionPath: 'users/uid-test/goals/second',
                data: '{}',
                operation: SyncOperation.create,
                createdAt: t2,
              ),
            );
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                itemId: 'first',
                collectionPath: 'users/uid-test/goals/first',
                data: '{}',
                operation: SyncOperation.create,
                createdAt: t1,
              ),
            );

        when(() => mockNetwork.isConnected).thenAnswer((_) async => true);

        final service = SyncService(
          db: db,
          networkInfo: mockNetwork,
          auth: mockAuth,
          firestore: mockFirestore,
          dispatchFn: orderedDispatch,
        )..start();
        await Future.delayed(const Duration(milliseconds: 50));
        service.dispose();

        expect(dispatched, ['second', 'first']);
      },
    );

    test(
      'item malformed (ArgumentError) di-purge langsung, item valid tetap diproses',
      () async {
        await insertQueueItem(
          itemId: 'malformed-1',
          path: 'users/{uid}/budget_settings',
        );
        await insertQueueItem(itemId: 'valid-1');
        when(() => mockNetwork.isConnected).thenAnswer((_) async => true);

        final dispatched = <String>[];
        final service = SyncService(
          db: db,
          networkInfo: mockNetwork,
          auth: mockAuth,
          firestore: mockFirestore,
          dispatchFn: (item, fs) async {
            // Meniru guard toFirestoreOp (#252)
            if (item.collectionPath.contains('{')) {
              throw ArgumentError.value(
                item.collectionPath,
                'collectionPath',
                'malformed',
              );
            }
            dispatched.add(item.itemId);
          },
        )..start();
        await Future.delayed(const Duration(milliseconds: 50));
        service.dispose();

        expect(dispatched, ['valid-1']); // item valid tetap terkirim
        final remaining = await db.select(db.syncQueue).get();
        expect(remaining, isEmpty); // malformed di-purge, valid terhapus normal
      },
    );
  });

  group('mutex', () {
    test('_processing flag mencegah concurrent processing', () async {
      await insertQueueItem();
      when(() => mockNetwork.isConnected).thenAnswer((_) async => true);

      // Buat dispatch lambat agar mutex sempat tercapture
      Future<void> slowDispatch(SyncQueueData item, FirebaseFirestore _) async {
        dispatchCallCount++;
        await Future.delayed(const Duration(milliseconds: 30));
      }

      final service = SyncService(
        db: db,
        networkInfo: mockNetwork,
        auth: mockAuth,
        firestore: mockFirestore,
        dispatchFn: slowDispatch,
      );

      // Trigger dua kali berturutan — hanya satu yang masuk
      service.start();
      service.start();
      await Future.delayed(const Duration(milliseconds: 100));
      service.dispose();

      expect(dispatchCallCount, 1);
    });
  });

  group('dispose', () {
    test('tidak throw saat dipanggil', () {
      final service = buildService()..start();
      expect(() => service.dispose(), returnsNormally);
    });
  });

  group('§7.2 saringan isi sebelum pencatatan', () {
    late List<Object> dicatat;

    setUp(() {
      dicatat = [];
      when(() => mockNetwork.isConnected).thenAnswer((_) async => true);
    });

    SyncService layanan({
      Future<void> Function(SyncQueueData, FirebaseFirestore)? dispatchFn,
    }) => SyncService(
      db: db,
      networkInfo: mockNetwork,
      auth: mockAuth,
      firestore: mockFirestore,
      dispatchFn: dispatchFn,
      recordError: (e, _) => dicatat.add(e),
    );

    void tanpaBudi() {
      expect(dicatat, hasLength(1));
      expect(dicatat.single.toString(), isNot(contains('Budi')));
      expect(dicatat.single.toString(), contains('galat tanpa isi'));
    }

    test('T14A.18 · galat konektivitas tersaring', () async {
      when(
        () => mockNetwork.isConnected,
      ).thenAnswer((_) => Future<bool>.error(_GalatBocor()));
      await layanan().requestFlush();
      tanpaBudi();
    });

    test('T14A.19 · galat putaran tersaring', () async {
      when(() => mockAuth.currentUser).thenThrow(_GalatBocor());
      await layanan().requestFlush();
      tanpaBudi();
    });

    test('T14A.20 · galat dispatch transien tersaring', () async {
      await insertQueueItem();
      await layanan(
        dispatchFn: (_, _) async => throw _GalatBocor(),
      ).requestFlush();
      tanpaBudi();
    });

    test('T14A.21 · JSON antrean rusak berisi nama tersaring', () async {
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              itemId: 's1',
              collectionPath: 'users/uid-test/splits/s1',
              data: '{"nama":"Budi"',
              operation: SyncOperation.create,
              createdAt: DateTime.now(),
            ),
          );
      await layanan().requestFlush(); // dispatcher asli
      tanpaBudi();
      expect(dicatat.single.toString(), contains('FormatException'));
    });

    test('T14A.22 · FirebaseException diteruskan utuh', () async {
      final galat = FirebaseException(plugin: 'firestore', code: 'unavailable');
      await insertQueueItem();
      await layanan(dispatchFn: (_, _) async => throw galat).requestFlush();
      expect(dicatat.single, same(galat));
    });
  });

  group('mencatat path yang sampai di server', () {
    late SentPaths sent;
    setUp(() {
      sent = SentPaths(sessionEpoch: () => db.sessionEpoch);
      when(() => mockNetwork.isConnected).thenAnswer((_) async => true);
    });

    SyncService bangun(
      Future<void> Function(SyncQueueData, FirebaseFirestore) kirim, {
      Duration batas = const Duration(seconds: 30),
    }) {
      final s = SyncService(
        db: db,
        networkInfo: mockNetwork,
        auth: mockAuth,
        firestore: mockFirestore,
        dispatchFn: kirim,
        dispatchTimeout: batas,
        recordError: (_, _) {},
        sentPaths: sent,
      );
      addTearDown(s.dispose);
      return s;
    }

    const goals = 'users/uid-test/goals';

    test('tulis dan hapus yang terkirim tercatat; yang gagal tidak', () async {
      await sisipAntrean(db, '$goals/a', SyncOperation.update);
      await sisipAntrean(db, '$goals/b', SyncOperation.delete);
      await sisipAntrean(db, '$goals/c', SyncOperation.update);
      await bangun((item, _) async {
        if (item.itemId == 'c') {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          );
        }
      }).requestFlush();
      expect(sent.since(0), {'$goals/a', '$goals/b'});
    });

    test('item dibuang selagi dikirim → tetap tercatat', () async {
      await sisipAntrean(db, '$goals/a', SyncOperation.update);
      final jawaban = Completer<void>();
      final f = bangun((_, _) => jawaban.future).requestFlush();
      await pumpEventQueue();
      await db.delete(db.syncQueue).go();
      jawaban.complete();
      await f;
      expect(sent.since(0), {'$goals/a'});
    });

    test('jawaban datang sesudah batas waktu → tetap tercatat', () async {
      await sisipAntrean(db, '$goals/a', SyncOperation.update);
      final jawaban = Completer<void>();
      await bangun(
        (_, _) => jawaban.future,
        batas: const Duration(milliseconds: 5),
      ).requestFlush();
      expect(sent.since(0), isEmpty);
      jawaban.complete();
      await pumpEventQueue();
      expect(sent.since(0), {'$goals/a'});
    });

    test('sesi berganti selagi dikirim → tidak tercatat', () async {
      await sisipAntrean(db, '$goals/a', SyncOperation.update);
      final jawaban = Completer<void>();
      final f = bangun((_, _) => jawaban.future).requestFlush();
      await pumpEventQueue();
      await db.clearAllLocalData();
      jawaban.complete();
      await f;
      expect(sent.since(0), isEmpty);
    });
  });
}
