import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';

void main() {
  const create = SyncOperation.create;
  const delete = SyncOperation.delete;
  const t1 = 'users/u1/transactions/t1';
  const penanda = {'id', 'deletedAt', 'serverUpdatedAt'};
  late FakeFirebaseFirestore fs;
  setUp(() => fs = FakeFirebaseFirestore());

  Future<void> kirimKe(
    String path,
    SyncOperation op, [
    Map<String, dynamic> data = const {},
  ]) => SyncDispatcher.dispatch(
    SyncQueueData(
      id: 1,
      itemId: path.split('/').last,
      collectionPath: path,
      data: jsonEncode(data),
      operation: op,
      createdAt: DateTime(2026, 12, 26),
    ),
    fs,
  );
  Future<void> kirim(
    SyncOperation op, [
    Map<String, dynamic> data = const {},
  ]) => kirimKe(t1, op, data);
  Future<Map<String, dynamic>?> isi() async => (await fs.doc(t1).get()).data();

  test('hapus transaksi → tersisa penanda tanpa isi lama', () async {
    await kirim(create, {
      'id': 't1',
      'amount': 5000,
      'note': 'soto',
      'date': '2026-12-26T10:00:00.000',
    });
    await kirim(delete);
    final d = (await isi())!;
    expect(d.keys.toSet(), penanda);
    expect(d['id'], 't1');
    expect(d['deletedAt'], isA<Timestamp>());
    expect(d['serverUpdatedAt'], isA<Timestamp>());
  });

  test('hapus transaksi split_* → penanda; hapus split → dokumen '
      'hilang', () async {
    const tx = 'users/u1/transactions/split_s1', split = 'users/u1/splits/s1';
    for (final path in [tx, split]) {
      await fs.doc(path).set({'id': 'x', 'amount': 5000});
      await kirimKe(path, delete);
    }
    final d = (await fs.doc(tx).get()).data()!;
    expect(d.keys.toSet(), penanda);
    expect(d['id'], 'split_s1');
    expect((await fs.doc(split).get()).exists, isFalse);
  });

  test('hapus dokumen yang belum pernah ada → penanda tetap '
      'tertulis', () async {
    await kirim(delete);
    expect((await isi())!.keys.toSet(), penanda);
  });

  for (final op in [create, SyncOperation.update]) {
    test('$op sesudah hapus → isi utuh tanpa deletedAt', () async {
      await kirim(delete);
      await kirim(op, {'id': 't1', 'amount': 5000});
      final d = (await isi())!;
      expect(d.keys.toSet(), {'id', 'amount', 'serverUpdatedAt'});
      expect(d['serverUpdatedAt'], isA<Timestamp>());
    });
  }

  test('update tetap menggabung: field cloud yang tidak dikirim '
      'bertahan', () async {
    await kirim(create, {'id': 't1', 'amount': 5000, 'note': 'soto'});
    await kirim(SyncOperation.update, {'id': 't1', 'amount': 7000});
    final d = (await isi())!;
    expect([d['amount'], d['note']], [7000, 'soto']);
  });

  test('goal dan kategori: delete tetap menghapus, set tanpa '
      'serverUpdatedAt', () async {
    for (final path in ['users/u1/goals/g1', 'users/u1/categories/kursus']) {
      await kirimKe(path, create, {'x': 1});
      expect((await fs.doc(path).get()).data(), {'x': 1});
      await kirimKe(path, delete);
      expect((await fs.doc(path).get()).exists, isFalse);
    }
  });
}
