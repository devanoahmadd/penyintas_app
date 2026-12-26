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
import 'package:penyintas_app/features/challenge/domain/entities/challenge_status.dart';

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
    Duration? batas,
  }) {
    final s = SyncService(
      db: db,
      networkInfo: net,
      auth: auth,
      firestore: fs ?? _Fs(),
      dispatchFn: dispatch,
      recordError: (e, _) => dicatat.add(e),
      dispatchTimeout: batas ?? const Duration(seconds: 30),
      isHeld: isHeld,
    );
    // Timer percobaan ulang tidak boleh menyala sesudah DB ditutup.
    addTearDown(s.dispose);
    return s;
  }

  Future<void> antre(
    String itemId,
    String path, {
    SyncOperation op = SyncOperation.create,
    DateTime? createdAt,
    String? data,
  }) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          itemId: itemId,
          collectionPath: path,
          data: data ?? '{"id":"$itemId"}',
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
        await s.requestFlush(
          manual: true,
        ); // putaran 1: create gagal, delete tertahan
        await s.requestFlush(manual: true); // putaran 2: create lalu delete
        expect((await fs.doc(path).get()).exists, isFalse);
        expect(await sisa(), isEmpty);
      },
    );
  });

  group('K2c — galat path split', () {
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
      await s.requestFlush(manual: true);
      await s.requestFlush(manual: true);
      await s.requestFlush(manual: true);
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

        await s.requestFlush(manual: true);
        expect(percobaan, ['create:split_a']);
        expect((await tx('split_a')).isSynced, isFalse);
        expect((await sisa()).map((e) => e.operation), [SyncOperation.update]);

        await s.requestFlush(manual: true);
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

  // Penjaga irisan: tiap cabang di bawah tak terkunci test plan T8.1–T8.18
  // (sabotase cermin-nya tetap hijau tanpa test ini).
  group('Irisan — penjaga sabotase cermin', () {
    test('T8.19 · item yang DIBUANG (ArgumentError) TIDAK menahan path-nya — '
        'item berikut ber-path sama tetap terkirim', () async {
      final percobaan = <String>[];
      await antre('M', 'users/u1/goals/M');
      await antre('M', 'users/u1/goals/M', op: SyncOperation.update);
      await svc((item, _) async {
        percobaan.add('${item.operation.name}:${item.itemId}');
        if (item.operation == SyncOperation.create) {
          throw ArgumentError('rusak');
        }
      }).requestFlush();
      expect(percobaan, ['create:M', 'update:M']);
      expect(await sisa(), isEmpty);
      expect(dicatat.map((e) => e.toString()), [
        'Exception: SyncQueue item malformed, dibuang: M — rusak',
      ]);
    });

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
        await s.requestFlush(manual: true);
        await s.requestFlush(manual: true);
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
      await s.requestFlush(manual: true);
      await s.requestFlush(manual: true);
      // Kiriman yang sama ditunggu ulang, bukan dikirim sebagai salinan.
      expect(percobaan, ['create:macet']);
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
      // Database yang tersegel tidak ditulis sama sekali: 'a' ikut tersisa.
      // Mengirimnya ulang aman, karena set dan delete idempoten.
      expect((await sisa()).map((i) => i.itemId), ['a', 'b']);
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

  group('nasib item', () {
    const sesaat = Duration(milliseconds: 20);
    FirebaseException galat(String kode) =>
        FirebaseException(plugin: 'cloud_firestore', code: kode);
    Future<void> macet() => Completer<void>().future;
    String pathTantangan(int minggu) => 'users/u1/challenges/$minggu';

    test('item berumur 30 hari → tetap dikirim', () async {
      await antre(
        'a',
        'users/u1/goals/a',
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
      );
      final kirim = <String>[];
      await svc((i, _) async => kirim.add(i.itemId)).requestFlush();
      expect(kirim, ['a']);
      expect(await sisa(), isEmpty);
    });

    test('timeout di item pertama → item path lain tidak dikirim di putaran '
        'itu', () async {
      await antre('a', 'users/u1/goals/a');
      await antre('b', 'users/u1/goals/b');
      final kirim = <String>[];
      await svc((i, _) {
        kirim.add(i.itemId);
        return macet();
      }, batas: sesaat).requestFlush();
      expect(kirim, ['a']);
      expect(await sisa(), hasLength(2));
      expect(
        dicatat.single.toString(),
        'Bad state: galat tanpa isi: TimeoutException',
      );
    });

    for (final kode in [
      'unavailable',
      'deadline-exceeded',
      'resource-exhausted',
      'unauthenticated',
    ]) {
      test('$kode → putaran berhenti, semua item tetap ada', () async {
        await antre('a', 'users/u1/goals/a');
        await antre('b', 'users/u1/goals/b');
        final kirim = <String>[];
        await svc((i, _) async {
          kirim.add(i.itemId);
          throw galat(kode);
        }).requestFlush();
        expect(kirim, ['a']);
        expect(await sisa(), hasLength(2));
      });
    }

    for (final kode in ['permission-denied', 'invalid-argument', 'internal']) {
      test('$kode → path sama tertahan, path lain terkirim, dicatat '
          'sekali', () async {
        await antre('a', 'users/u1/goals/a');
        await antre('a', 'users/u1/goals/a', op: SyncOperation.update);
        await antre('b', 'users/u1/goals/b');
        final kirim = <String>[];
        final s = svc((i, _) async {
          kirim.add(i.itemId);
          if (i.itemId == 'a') throw galat(kode);
        });
        await s.requestFlush(manual: true);
        expect(kirim, ['a', 'b']);
        expect(await sisa(), hasLength(2));
        await s.requestFlush(manual: true);
        expect(dicatat, hasLength(1));
      });
    }

    // Rules `categories` belum dideploy: klien baru harus tetap mengirim yang
    // lain, dan kategorinya terkirim sendiri begitu rules menyusul.
    test('kategori ditolak rules → tertahan, transaksi sesudahnya '
        'terkirim', () async {
      await antre('kursus', 'users/u1/categories/kursus');
      await sisipTx('t1');
      await antre('t1', 'users/u1/transactions/t1');
      final kirim = <String>[];
      await svc((i, _) async {
        kirim.add(i.itemId);
        if (i.itemId == 'kursus') throw galat('permission-denied');
      }).requestFlush();
      expect(kirim, ['kursus', 't1']);
      expect((await sisa()).map((q) => q.collectionPath), [
        'users/u1/categories/kursus',
      ]);
      expect((await tx('t1')).isSynced, isTrue);
    });

    test('split invalid-argument → disimpan', () async {
      await antre('s1', 'users/u1/splits/s1');
      await svc((_, _) async => throw galat('invalid-argument')).requestFlush();
      expect(await sisa(), hasLength(1));
    });

    test('item milik uid lain → tidak dikirim, tidak dihapus', () async {
      await antre('a', 'users/u2/goals/a');
      await antre('b', 'users/u11/goals/b');
      var n = 0;
      await svc((_, _) async => n++).requestFlush();
      expect(n, 0);
      expect(await sisa(), hasLength(2));
    });

    test('timeout lalu putaran baru → dispatch dipanggil sekali untuk item '
        'itu', () async {
      await antre('a', 'users/u1/goals/a');
      var n = 0;
      final s = svc((_, _) {
        n++;
        return macet();
      }, batas: sesaat);
      await s.requestFlush(manual: true);
      await s.requestFlush(manual: true);
      expect(n, 1);
    });

    test('kiriman terlambat sukses → item terhapus dan transaksi bertanda '
        'terkirim', () async {
      await sisipTx('t1');
      await antre('t1', 'users/u1/transactions/t1');
      final c = Completer<void>();
      await svc((_, _) => c.future, batas: sesaat).requestFlush();
      expect((await tx('t1')).isSynced, isFalse);
      c.complete();
      await pumpEventQueue();
      expect(await sisa(), isEmpty);
      expect((await tx('t1')).isSynced, isTrue);
    });

    test('kiriman terlambat sukses → sisa antrean ikut dikirim', () async {
      await antre('a', 'users/u1/goals/a');
      await antre('b', 'users/u1/goals/b');
      final c = Completer<void>();
      await svc(
        (i, _) => i.itemId == 'a' ? c.future : Future.value(),
        batas: sesaat,
      ).requestFlush();
      c.complete();
      await pumpEventQueue();
      expect(await sisa(), isEmpty);
    });

    for (final cara in ['epoch', 'uid', 'ditahan']) {
      test('kiriman terlambat sukses sesudah $cara berganti → tidak menulis '
          'apa pun', () async {
        await antre('a', 'users/u1/goals/a');
        final lama = (await sisa()).single.id;
        final c = Completer<void>();
        var ditahan = false;
        await svc(
          (_, _) => c.future,
          batas: sesaat,
          isHeld: (_) => ditahan,
        ).requestFlush();
        switch (cara) {
          case 'epoch': // akun yang sama masuk lagi: hanya epoch yang berbeda
            await db.clearAllLocalData();
            db.openSessionSeal();
            await db
                .into(db.syncQueue)
                .insert(
                  SyncQueueCompanion.insert(
                    id: Value(lama),
                    itemId: 'baru',
                    collectionPath: 'users/u1/goals/a',
                    data: '{}',
                    operation: SyncOperation.create,
                    createdAt: DateTime.now(),
                  ),
                );
          case 'uid':
            final u2 = _User();
            when(() => u2.uid).thenReturn('u2');
            when(() => auth.currentUser).thenReturn(u2);
          case 'ditahan':
            ditahan = true;
        }
        c.complete();
        await pumpEventQueue();
        expect(await sisa(), hasLength(1));
      });
    }

    test('kiriman terlambat ditolak → dicatat, item disimpan, dikirim ulang di '
        'putaran berikutnya', () async {
      await antre('a', 'users/u1/goals/a');
      final c = Completer<void>();
      var n = 0;
      final s = svc(
        (_, _) => n++ == 0 ? c.future : Future.value(),
        batas: sesaat,
      );
      await s.requestFlush(manual: true);
      dicatat.clear();
      c.completeError(galat('permission-denied'));
      await pumpEventQueue();
      expect(n, 1);
      expect(dicatat, hasLength(1));
      expect(await sisa(), hasLength(1));
      await s.requestFlush(manual: true);
      expect(n, 2);
      expect(await sisa(), isEmpty);
    });

    test('diubah selagi dikirim → isSynced tetap false sampai item kedua '
        'terkirim', () async {
      await sisipTx('t1');
      await antre('t1', 'users/u1/transactions/t1');
      final tanda = <bool>[];
      final s = svc((i, _) async {
        tanda.add((await tx('t1')).isSynced);
        if (tanda.length == 1) {
          await antre(
            't1',
            'users/u1/transactions/t1',
            op: SyncOperation.update,
          );
        }
      });
      await s.requestFlush(manual: true);
      await s.requestFlush(manual: true);
      expect(tanda, [false, false]);
      expect((await tx('t1')).isSynced, isTrue);
    });

    test('createdAt mundur → urutan kirim menurut id', () async {
      await antre('a', 'users/u1/goals/a', createdAt: DateTime(2026, 9, 2));
      await antre('b', 'users/u1/goals/b', createdAt: DateTime(2026, 9, 1));
      final kirim = <String>[];
      await svc((i, _) async => kirim.add(i.itemId)).requestFlush();
      expect(kirim, ['a', 'b']);
    });

    for (final (selisih, hasil) in [(0, true), (1, false)]) {
      test('streak: markedAt berselisih $selisih detik → isSynced '
          '$hasil', () async {
        final kirim = DateTime.utc(2026, 9, 3, 10, 0, 0, 456); // ada milidetik
        await db
            .into(db.streakDayMarks)
            .insert(
              StreakDayMarksCompanion.insert(
                dayKey: const Value(20260903),
                markedAt: kirim.add(Duration(seconds: selisih)),
                timezone: 'WIB',
              ),
            );
        await antre(
          '20260903',
          'users/u1/streak_marks/20260903',
          data: '{"markedAt":${kirim.millisecondsSinceEpoch}}',
        );
        await svc((_, _) async {}).requestFlush();
        expect(
          (await db.select(db.streakDayMarks).getSingle()).isSynced,
          hasil,
        );
      });

      test('tantangan: updatedAt berselisih $selisih detik → isSynced '
          '$hasil', () async {
        final kirim = DateTime.utc(2026, 9, 3, 10);
        await db
            .into(db.weeklyChallenges)
            .insert(
              WeeklyChallengesCompanion.insert(
                weekKey: const Value(20260831),
                status: ChallengeStatus.active,
                timezone: 'WIB',
                createdAt: kirim,
                updatedAt: kirim.add(Duration(seconds: selisih)),
              ),
            );
        await antre(
          '20260831',
          pathTantangan(20260831),
          data: '{"updatedAt":${kirim.millisecondsSinceEpoch}}',
        );
        await svc((_, _) async {}).requestFlush();
        expect(
          (await db.select(db.weeklyChallenges).getSingle()).isSynced,
          hasil,
        );
      });
    }

    test('item dibuang sebelum gilirannya → tidak dikirim', () async {
      await antre('a', 'users/u1/goals/a');
      await antre(
        '20260903',
        'users/u1/streak_marks/20260903',
        op: SyncOperation.delete,
      );
      final kirim = <String>[];
      await svc((i, _) async {
        kirim.add(i.itemId);
        await (db.delete(
          db.syncQueue,
        )..where((t) => t.itemId.equals('20260903'))).go();
      }).requestFlush();
      expect(kirim, ['a']);
    });

    test('item di-purge selagi dikirim → tidak menandai apa pun', () async {
      await sisipTx('t1');
      await antre('t1', 'users/u1/transactions/t1');
      await svc((_, _) async {
        await db.delete(db.syncQueue).go();
      }).requestFlush();
      expect((await tx('t1')).isSynced, isFalse);
    });
  });
}
