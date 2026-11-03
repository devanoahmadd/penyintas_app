import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

/// S-A2 — `sourceSplitId` hanya selamat dari penulis lain (versi app lama)
/// karena jalur update remote TIDAK menimpa dokumen: `.update()`, bukan `.set()`.
void main() {
  test(
    'T7.6 · updateTransaction remote memakai update(): field milik penulis lain bertahan',
    () async {
      final fs = FakeFirebaseFirestore();
      final auth = _Auth();
      final user = _User();
      when(() => auth.currentUser).thenReturn(user);
      when(() => user.uid).thenReturn('u1');
      await fs.doc('users/u1/transactions/split_s1').set({
        'id': 'split_s1',
        'sourceSplitId': 's1',
        'amount': 1,
      });
      final ds = TransactionRemoteDataSourceImpl(auth: auth, firestore: fs);
      // Model dari versi app yang TIDAK mengenal sourceSplitId (null → field tak ditulis).
      await ds.updateTransaction(
        TransactionModel(
          id: 'split_s1',
          amount: 5000,
          category: 'food',
          type: TransactionType.expense,
          date: DateTime(2026, 9, 24),
          isFixed: false,
          isSynced: false,
          createdAt: DateTime(2026, 9, 24),
          updatedAt: DateTime(2026, 9, 25),
        ),
      );
      final doc = (await fs.doc('users/u1/transactions/split_s1').get())
          .data()!;
      expect(doc['amount'], 5000);
      expect(doc['sourceSplitId'], 's1');
    },
  );
}
