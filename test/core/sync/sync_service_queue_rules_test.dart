import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';

class _Net extends Mock implements NetworkInfo {}

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Fs extends Mock implements FirebaseFirestore {}

void main() {
  late AppDatabase db;
  late _Net net;
  late _Auth auth;
  late List<Object> dicatat;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    net = _Net();
    auth = _Auth();
    final user = _User();
    dicatat = [];
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.uid).thenReturn('u1');
    when(() => net.isConnected).thenAnswer((_) async => true);
  });
  tearDown(() => db.close());

  SyncService svc(
    Future<void> Function(SyncQueueData, FirebaseFirestore) dispatch, {
    FirebaseFirestore? fs,
    bool Function(String uid)? isHeld,
  }) => SyncService(
    db: db,
    networkInfo: net,
    auth: auth,
    firestore: fs ?? _Fs(),
    dispatchFn: dispatch,
    recordError: (e, _) => dicatat.add(e),
    isHeld: isHeld,
  );

  Future<void> antre(
    String itemId,
    String path, {
    SyncOperation op = SyncOperation.create,
    DateTime? createdAt,
  }) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          itemId: itemId,
          collectionPath: path,
          data: '{"id":"$itemId"}',
          operation: op,
          createdAt: createdAt ?? DateTime.now(),
        ),
      );

  Future<List<SyncQueueData>> sisa() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

  Future<void> sisipTx(String txId) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          txId: txId,
          amount: 30000,
          category: 'food',
          type: 'expense',
          date: DateTime(2026, 9, 24),
          createdAt: DateTime(2026, 9, 24),
          updatedAt: DateTime(2026, 9, 24),
        ),
      );

  Future<Transaction> tx(String txId) => (db.select(
    db.transactions,
  )..where((t) => t.txId.equals(txId))).getSingle();

  group('requestFlush (R5, P2)', () {
    test('T8.2 · selesai setelah satu putaran berhasil', () async {
      await antre('a', 'users/u1/goals/a');
      await svc((_, _) async {}).requestFlush();
      expect(await sisa(), isEmpty);
    });

    test('T8.3 · selesai juga saat dispatch gagal; item tetap', () async {
      await antre('a', 'users/u1/goals/a');
      await svc((_, _) async => throw Exception('putus')).requestFlush();
      expect(await sisa(), hasLength(1));
    });

    test('T8.4 · tanpa jaringan → selesai segera tanpa dispatch', () async {
      when(() => net.isConnected).thenAnswer((_) async => false);
      var dipanggil = 0;
      await antre('a', 'users/u1/goals/a');
      await svc((_, _) async => dipanggil++).requestFlush();
      expect(dipanggil, 0);
    });

    test(
      'T8.24 · galat saat memeriksa konektivitas → dianggap offline: selesai '
      'tanpa melempar, dicatat SEKALI, tanpa dispatch, item tetap',
      () async {
        // NetworkInfoImpl.checkConnectivity() bisa melempar (di luar try-nya).
        when(() => net.isConnected).thenAnswer(
          (_) => Future<bool>.error(Exception('checkConnectivity gagal')),
        );
        var dipanggil = 0;
        await antre('a', 'users/u1/goals/a');
        await expectLater(
          svc((_, _) async => dipanggil++).requestFlush(),
          completes,
        );
        expect(dipanggil, 0);
        expect(dicatat.map((e) => e.toString()), [
          'Bad state: galat tanpa isi: _Exception',
        ]);
        expect(await sisa(), hasLength(1));
      },
    );

    test(
      'T8.5 · P2: requestFlush saat putaran berjalan → putaran susulan mengirim item yang masuk di tengah',
      () async {
        final gerbang = Completer<void>();
        final mulaiA = Completer<void>();
        final terkirim = <String>[];
        final s = svc((item, _) async {
          if (item.itemId == 'A') {
            if (!mulaiA.isCompleted) mulaiA.complete();
            await gerbang.future;
          }
          terkirim.add(item.itemId);
        });
        await antre('A', 'users/u1/goals/A');
        final pertama = s.requestFlush();
        // Sinkron lewat Completer, bukan pumpEventQueue: dispatch A baru
        // dimulai SESUDAH putaran 1 memuat [A], jadi B pasti masuk di tengah.
        await mulaiA.future;
        await antre('B', 'users/u1/goals/B');
        final kedua = s.requestFlush();
        gerbang.complete();
        await kedua;
        expect(terkirim, ['A', 'B']);
        await pertama;
        expect(await sisa(), isEmpty);
      },
    );
  });

  group('K2a — urutan per path', () {
    test(
      'T8.6 · item gagal menahan item berikutnya ber-path SAMA; path lain tetap jalan',
      () async {
        final percobaan = <String>[];
        await antre('X', 'users/u1/splits/X');
        await antre('X', 'users/u1/splits/X', op: SyncOperation.delete);
        await antre('Y', 'users/u1/goals/Y');
        await svc((item, _) async {
          percobaan.add('${item.operation.name}:${item.itemId}');
          if (item.itemId == 'X' && item.operation == SyncOperation.create) {
            throw Exception('transien');
          }
        }).requestFlush();
        expect(percobaan, ['create:X', 'create:Y']);
        expect((await sisa()).map((e) => e.operation), [
          SyncOperation.create,
          SyncOperation.delete,
        ]);
      },
    );

    test(
      'T8.7 · create gagal sementara + delete → TIDAK ada dokumen zombie di cloud',
      () async {
        final fs = FakeFirebaseFirestore();
        var gagalSekali = true;
        const path = 'users/u1/splits/X';
        await antre('X', path);
        await antre('X', path, op: SyncOperation.delete);
        final s = svc((item, f) async {
          if (gagalSekali && item.operation == SyncOperation.create) {
            gagalSekali = false;
            throw Exception('timeout');
          }
          await SyncDispatcher.dispatch(item, f);
        }, fs: fs);
        await s.requestFlush(); // putaran 1: create gagal, delete tertahan
        await s.requestFlush(); // putaran 2: create lalu delete
        expect((await fs.doc(path).get()).exists, isFalse);
        expect(await sisa(), isEmpty);
      },
    );
  });

  group('K2c — umur & galat permanen', () {
    test(
      'T8.8 · item path split berumur 8 hari TIDAK dibuang; path lain tetap ber-TTL',
      () async {
        final tua = DateTime.now().subtract(const Duration(days: 8));
        await antre('s', 'users/u1/splits/s', createdAt: tua);
        await antre('t', 'users/u1/transactions/split_s', createdAt: tua);
        await antre('g', 'users/u1/goals/g', createdAt: tua);
        await svc((_, _) async => throw Exception('putus')).requestFlush();
        expect((await sisa()).map((e) => e.itemId).toSet(), {'s', 't'});
      },
    );

    test(
      'T8.9 · invalid-argument di path split → dibuang + dicatat; di path lain → tetap',
      () async {
        await antre('s', 'users/u1/splits/s');
        await antre('g', 'users/u1/goals/g');
        await svc(
          (_, _) async => throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'invalid-argument',
          ),
        ).requestFlush();
        expect((await sisa()).map((e) => e.itemId), ['g']);
        expect(dicatat, hasLength(2)); // pembuangan s + galat pertama g
      },
    );

    test(
      'T8.10 · permission-denied (App Check) & galat jaringan di path split → TETAP (Rev 11, E32)',
      () async {
        await antre('s', 'users/u1/splits/s');
        await antre('t', 'users/u1/transactions/split_s');
        await svc(
          (item, _) async => item.itemId == 's'
              ? throw FirebaseException(
                  plugin: 'cloud_firestore',
                  code: 'permission-denied',
                )
              : throw Exception('jaringan'),
        ).requestFlush();
        expect((await sisa()).map((e) => e.itemId), ['s', 't']);
      },
    );

    test('T8.11 · galat transien dicatat SEKALI per item per sesi', () async {
      await antre('a', 'users/u1/goals/a');
      final s = svc((_, _) async => throw Exception('putus'));
      await s.requestFlush();
      await s.requestFlush();
      await s.requestFlush();
      expect(dicatat, hasLength(1));
    });
  });

  group('P1 — markSynced setelah antrean', () {
    test(
      'T8.12 · create transaksi terkirim & tak ada item lain path itu → isSynced true',
      () async {
        await sisipTx('split_a');
        await antre('split_a', 'users/u1/transactions/split_a');
        await svc((_, _) async {}).requestFlush();
        final r = await tx('split_a');
        expect(r.isSynced, isTrue);
        expect(r.syncedAt, isNotNull);
      },
    );

    test(
      'T8.13 · masih ada item lain ber-path sama (gagal) → TETAP false',
      () async {
        await sisipTx('split_a');
        await antre('split_a', 'users/u1/transactions/split_a');
        await antre(
          'split_a',
          'users/u1/transactions/split_a',
          op: SyncOperation.update,
        );
        await svc((item, _) async {
          if (item.operation == SyncOperation.update) throw Exception('putus');
        }).requestFlush();
        expect((await tx('split_a')).isSynced, isFalse);
      },
    );

    test(
      'T8.14 · item delete & path non-transaksi tak menyentuh tabel transaksi',
      () async {
        await sisipTx('a');
        await antre('a', 'users/u1/transactions/a', op: SyncOperation.delete);
        await antre('a', 'users/u1/goals/a');
        await svc((_, _) async {}).requestFlush();
        expect((await tx('a')).isSynced, isFalse);
      },
    );

    test(
      'T8.25 · update ber-path sama yang masuk SELAMA dispatch create → isSynced '
      'TETAP false & update tersisa; putaran berikut mengirimnya lalu menandai',
      () async {
        const path = 'users/u1/transactions/split_a';
        final percobaan = <String>[];
        var disisipkan = false;
        await sisipTx('split_a');
        await antre('split_a', path);
        final s = svc((item, _) async {
          percobaan.add('${item.operation.name}:${item.itemId}');
          if (disisipkan) return;
          disisipkan = true;
          // Masuk SELAMA create terkirim: tak ada di daftar `items` putaran ini,
          // hanya terlihat lewat pembacaan DB di _setelahTerkirim.
          await antre('split_a', path, op: SyncOperation.update);
        });

        await s.requestFlush();
        expect(percobaan, ['create:split_a']);
        expect((await tx('split_a')).isSynced, isFalse);
        expect((await sisa()).map((e) => e.operation), [SyncOperation.update]);

        await s.requestFlush();
        expect(percobaan, ['create:split_a', 'update:split_a']);
        final r = await tx('split_a');
        expect(r.isSynced, isTrue);
        expect(r.syncedAt, isNotNull);
        expect(await sisa(), isEmpty);
      },
    );
  });

  test('T8.15 · hasPendingItems', () async {
    final s = svc((_, _) async {});
    expect(await s.hasPendingItems(), isFalse);
    await antre('a', 'users/u1/goals/a');
    expect(await s.hasPendingItems(), isTrue);
  });

  test(
    'T8.17 · V16: dispatch menggantung → habis waktu = transien; requestFlush SELESAI; path lain tetap jalan',
    () async {
      final terkirim = <String>[];
      final s = SyncService(
        db: db,
        networkInfo: net,
        auth: auth,
        firestore: _Fs(),
        // Jaringan "tersambung" tapi paket dibuang: Future set() tak pernah selesai.
        dispatchFn: (item, _) => item.itemId == 'macet'
            ? Completer<void>().future
            : Future(() => terkirim.add(item.itemId)),
        recordError: (e, _) => dicatat.add(e),
        dispatchTimeout: const Duration(milliseconds: 50),
      );
      await antre('macet', 'users/u1/splits/macet');
      await antre('macet', 'users/u1/splits/macet', op: SyncOperation.delete);
      await antre('lain', 'users/u1/goals/lain');
      await s.requestFlush(); // tanpa timeout V16 baris ini tak pernah selesai
      expect(terkirim, ['lain']);
      expect((await sisa()).map((e) => e.operation), [
        SyncOperation.create,
        SyncOperation.delete,
      ]); // K2a menahan delete
      expect(
        dicatat.single.toString(),
        'Bad state: galat tanpa isi: TimeoutException',
      );
    },
  );

  // Penjaga irisan: tiap cabang di bawah tak terkunci test plan T8.1–T8.18
  // (sabotase cermin-nya tetap hijau tanpa test ini).
  group('Irisan — penjaga sabotase cermin', () {
    test(
      'T8.19 · K2a×K2c: item yang DIBUANG (invalid-argument split, ArgumentError) '
      'TIDAK menahan path-nya — item berikut ber-path sama tetap terkirim',
      () async {
        final percobaan = <String>[];
        await antre('X', 'users/u1/splits/X');
        await antre('X', 'users/u1/splits/X', op: SyncOperation.delete);
        await antre('M', 'users/u1/goals/M');
        await antre('M', 'users/u1/goals/M', op: SyncOperation.update);
        await svc((item, _) async {
          percobaan.add('${item.operation.name}:${item.itemId}');
          if (item.operation != SyncOperation.create) return;
          if (item.itemId == 'X') {
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'invalid-argument',
            );
          }
          throw ArgumentError('rusak');
        }).requestFlush();
        expect(percobaan, ['create:X', 'delete:X', 'create:M', 'update:M']);
        expect(await sisa(), isEmpty);
        expect(dicatat.map((e) => e.toString()), [
          'Exception: SyncQueue item split ditolak permanen (invalid-argument), dibuang: X',
          'Exception: SyncQueue item malformed, dibuang: M — rusak',
        ]);
      },
    );

    test(
      'T8.20 · K2a×K2c: permission-denied di path split TETAP & MENAHAN item '
      'berikut ber-path sama lintas putaran; dicatat sekali',
      () async {
        final percobaan = <String>[];
        await antre('s', 'users/u1/splits/s');
        await antre('s', 'users/u1/splits/s', op: SyncOperation.delete);
        final s = svc((item, _) async {
          percobaan.add('${item.operation.name}:${item.itemId}');
          if (item.operation == SyncOperation.create) {
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            );
          }
        });
        await s.requestFlush();
        await s.requestFlush();
        expect(percobaan, ['create:s', 'create:s']);
        expect((await sisa()).map((e) => e.operation), [
          SyncOperation.create,
          SyncOperation.delete,
        ]);
        expect(dicatat, hasLength(1));
        expect((dicatat.single as FirebaseException).code, 'permission-denied');
      },
    );

    test('T8.21 · V16×K2a: timeout lintas putaran tetap menahan path & dicatat '
        'SEKALI per item per sesi', () async {
      final percobaan = <String>[];
      final s = SyncService(
        db: db,
        networkInfo: net,
        auth: auth,
        firestore: _Fs(),
        dispatchFn: (item, _) {
          percobaan.add('${item.operation.name}:${item.itemId}');
          return Completer<void>().future;
        },
        recordError: (e, _) => dicatat.add(e),
        dispatchTimeout: const Duration(milliseconds: 50),
      );
      await antre('macet', 'users/u1/splits/macet');
      await antre('macet', 'users/u1/splits/macet', op: SyncOperation.delete);
      await s.requestFlush();
      await s.requestFlush();
      expect(percobaan, ['create:macet', 'create:macet']);
      expect((await sisa()).map((e) => e.operation), [
        SyncOperation.create,
        SyncOperation.delete,
      ]);
      expect(dicatat, hasLength(1));
      expect(
        dicatat.single.toString(),
        'Bad state: galat tanpa isi: TimeoutException',
      );
    });

    test('T8.22 · P1×K2a: item path LAIN yang gagal/menunggu tak menghalangi '
        'isSynced transaksi', () async {
      await sisipTx('split_a');
      await antre('g', 'users/u1/goals/g'); // gagal → goals/g tertahan
      await antre('split_a', 'users/u1/transactions/split_a');
      await antre('k', 'users/u1/goals/k'); // masih menunggu saat split_a dicek
      await svc((item, _) async {
        if (item.itemId == 'g') throw Exception('putus');
      }).requestFlush();
      final r = await tx('split_a');
      expect(r.isSynced, isTrue);
      expect(r.syncedAt, isNotNull);
      expect((await sisa()).map((e) => e.itemId), ['g']);
    });

    test('T8.23 · P1: create lalu update ber-path sama keduanya terkirim → '
        'ditandai oleh item TERAKHIR (update = non-delete)', () async {
      await sisipTx('split_a');
      await antre('split_a', 'users/u1/transactions/split_a');
      await antre(
        'split_a',
        'users/u1/transactions/split_a',
        op: SyncOperation.update,
      );
      await svc((_, _) async {}).requestFlush();
      final r = await tx('split_a');
      expect(r.isSynced, isTrue);
      expect(r.syncedAt, isNotNull);
      expect(await sisa(), isEmpty);
    });
  });

  group('sesi berakhir', () {
    setUp(() async {
      await antre('a', 'users/u1/goals/a');
      await antre('b', 'users/u1/goals/b');
    });

    test('tersegel → tidak ada yang dikirim, antrean utuh', () async {
      db.sessionSealed = true;
      final dikirim = <String>[];
      await svc((i, _) async => dikirim.add(i.itemId)).requestFlush();
      expect(dikirim, isEmpty);
      expect(await sisa(), hasLength(2));
    });

    test('segel tertutup di tengah putaran → item berikutnya tidak '
        'dikirim', () async {
      final dikirim = <String>[];
      await svc((i, _) async {
        dikirim.add(i.itemId);
        db.sessionSealed = true;
      }).requestFlush();
      expect(dikirim, ['a']);
      expect((await sisa()).map((i) => i.itemId), ['b']);
    });

    test('akun berganti di tengah putaran → item berikutnya tidak '
        'dikirim', () async {
      final lain = _User();
      when(() => lain.uid).thenReturn('u2');
      final dikirim = <String>[];
      await svc((i, _) async {
        dikirim.add(i.itemId);
        when(() => auth.currentUser).thenReturn(lain);
      }).requestFlush();
      expect(dikirim, ['a']);
    });

    test('akun ditahan → tidak dikirim, antrean utuh', () async {
      final dikirim = <String>[];
      await svc(
        (i, _) async => dikirim.add(i.itemId),
        isHeld: (uid) => uid == 'u1',
      ).requestFlush();
      expect(dikirim, isEmpty);
      expect(await sisa(), hasLength(2));
    });
  });
}
