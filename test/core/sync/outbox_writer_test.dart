import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';

import '../../helpers/penulis.dart';

void main() {
  late AppDatabase db;
  late AuthTiruan auth;
  late int flush;
  late List<String> dicatat;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = authDengan('u1');
    flush = 0;
    dicatat = [];
  });
  tearDown(() => db.close());

  OutboxWriter w({Future<void> Function()? requestFlush}) => penulis(
    db,
    auth,
    requestFlush: requestFlush ?? () async => flush++,
    recordError: (e, _) => dicatat.add('$e'),
  );

  Future<void> sisip(String id) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          txId: id,
          amount: 1,
          category: 'food',
          type: 'expense',
          date: DateTime(2026, 9, 3),
          createdAt: DateTime(2026, 9, 3),
          updatedAt: DateTime(2026, 9, 3),
        ),
      );
  Future<int> jumlah() async => (await db.select(db.transactions).get()).length;
  Future<List<SyncQueueData>> antrean() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

  Future<void> antre(OutboxTx tx, String id) => tx.enqueue(
    path: 'transactions/$id',
    operation: SyncOperation.create,
    data: {'id': id},
  );

  Future<void> kosong() async {
    expect(await jumlah(), 0);
    expect(await antrean(), isEmpty);
    await pumpEventQueue();
    expect(flush, 0);
  }

  test('sukses → baris dan item ada, flush diminta sekali', () async {
    final r = await w().write((tx) async {
      await sisip('a');
      await antre(tx, 'a');
      return tx.uid;
    }, onError: const CacheFailure());
    expect(r, const Right<Failure, String>('u1'));
    expect(await jumlah(), 1);
    final q = (await antrean()).single;
    expect(
      (q.itemId, q.collectionPath, q.operation, jsonDecode(q.data)['id']),
      ('a', 'users/u1/transactions/a', SyncOperation.create, 'a'),
    );
    expect(flush, 1);
  });

  test('body melempar → tidak ada baris, tidak ada item, '
      'Left(onError)', () async {
    final r = await w().write((tx) async {
      await sisip('a');
      await antre(tx, 'a');
      throw const FormatException('note: Budi');
    }, onError: const ValidationFailure());
    expect(r, const Left<Failure, Never>(ValidationFailure()));
    await kosong();
    expect(dicatat.single, isNot(contains('Budi')));
  });

  test('abort → Left(failure itu), semua batal', () async {
    final r = await w().write((tx) async {
      await sisip('a');
      await antre(tx, 'a');
      tx.abort(const ValidationFailure('x'));
    }, onError: const CacheFailure());
    expect(r, const Left<Failure, void>(ValidationFailure('x')));
    await kosong();
    expect(dicatat, isEmpty);
  });

  for (final cara in ['tanpa login', 'tersegel']) {
    test('$cara → NotSignedInFailure, body tidak dipanggil', () async {
      cara == 'tersegel'
          ? db.sessionSealed = true
          : when(() => auth.currentUser).thenReturn(null);
      var dipanggil = false;
      final r = await w().write((_) async {
        dipanggil = true;
      }, onError: const CacheFailure());
      expect(r, const Left<Failure, void>(NotSignedInFailure()));
      expect(dipanggil, isFalse);
    });
  }

  for (final (nama, akhir) in <(String, void Function(OutboxTx))>[
    ('selesai', (_) {}),
    ('melempar', (_) => throw StateError('x')),
    ('abort', (tx) => tx.abort(const CacheFailure())),
  ]) {
    test('sesi berganti di tengah body lalu $nama → SessionChangedFailure, '
        'semua batal, tidak dicatat', () async {
      final r = await w().write((tx) async {
        await sisip('a');
        await antre(tx, 'a');
        db.sessionEpoch++;
        akhir(tx);
      }, onError: const CacheFailure());
      expect(r, const Left<Failure, void>(SessionChangedFailure()));
      await kosong();
      expect(dicatat, isEmpty);
    });
  }

  test('dua enqueue → dua item, urut, flush sekali', () async {
    await w().write((tx) async {
      await antre(tx, 'b');
      await antre(tx, 'a');
    }, onError: const CacheFailure());
    expect((await antrean()).map((q) => q.itemId), ['b', 'a']);
    expect(flush, 1);
  });

  test('tanpa enqueue → flush tidak diminta', () async {
    await w().write((_) => sisip('a'), onError: const CacheFailure());
    await pumpEventQueue();
    expect(await jumlah(), 1);
    expect(flush, 0);
  });

  for (final (nama, f) in <(String, Future<void> Function())>[
    ('melempar sinkron', () => throw StateError('flush')),
    ('gagal', () async => throw StateError('flush')),
    ('tidak pernah selesai', () => Completer<void>().future),
  ]) {
    test('requestFlush $nama → tetap Right, tanpa menunggu', () async {
      final r = await w(requestFlush: f)
          .write((tx) => antre(tx, 'a'), onError: const CacheFailure())
          .timeout(const Duration(seconds: 2));
      expect(r.isRight(), isTrue);
      await pumpEventQueue();
      expect(await antrean(), hasLength(1));
    });
  }
}
