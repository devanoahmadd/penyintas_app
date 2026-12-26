import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/firestore_op.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';

SyncQueueData _item(String path, SyncOperation op) => SyncQueueData(
  id: 1,
  itemId: 'x',
  collectionPath: path,
  data: '{"id":"x"}',
  operation: op,
  createdAt: DateTime(2026, 9, 24),
);

void main() {
  test(
    'T8.18 · V5: set dokumen split mendapat serverUpdatedAt (Timestamp server), begitu juga transaksi; toFirestoreOp tetap murni',
    () async {
      final fs = FakeFirebaseFirestore();
      await SyncDispatcher.dispatch(
        _item('users/u1/splits/s1', SyncOperation.create),
        fs,
      );
      await SyncDispatcher.dispatch(
        _item('users/u1/transactions/split_s1', SyncOperation.create),
        fs,
      );
      expect(
        (await fs.doc('users/u1/splits/s1').get()).data()!['serverUpdatedAt'],
        isA<Timestamp>(),
      );
      expect(
        (await fs.doc('users/u1/transactions/split_s1').get())
            .data()!['serverUpdatedAt'],
        isA<Timestamp>(),
      );
      // Sentinel tak masuk ke operasi murni (antrean tetap JSON polos).
      for (final path in [
        'users/u1/splits/s1',
        'users/u1/transactions/split_s1',
      ]) {
        final op = toFirestoreOp(_item(path, SyncOperation.create)) as SetOp;
        expect(op.data.containsKey('serverUpdatedAt'), isFalse);
        expect(
          toFirestoreOp(_item(path, SyncOperation.delete)),
          isA<DeleteOp>(),
        );
      }
    },
  );
}
