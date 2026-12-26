import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_remote_datasource.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';

import '../../../../helpers/firestore_doc_mock.dart';

class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

void main() {
  late FakeFirebaseFirestore firestore;
  late MockFirebaseAuth auth;
  late MockUser user;
  late BillRemoteDatasourceImpl datasource;

  const tUid = 'uid-test';

  final tModel = BillModel(
    cloudId: 'bill-123',
    name: 'Kos Bulanan',
    estimatedAmount: 750000,
    category: 'Sewa',
    isFixedNeed: true,
    notes: 'Bayar ke Bu Tini',
    dueDate: DateTime.fromMillisecondsSinceEpoch(1798675200000),
    recurrence: Recurrence.monthly,
    installmentsPaid: 0,
    dueDayOfMonth: 5,
    reminderDaysBefore: 3,
    reminderEnabled: true,
    status: BillStatus.active,
    createdAt: DateTime.fromMillisecondsSinceEpoch(1751700000000),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(1751700000000),
  );

  setUp(() {
    firestore = FakeFirebaseFirestore();
    auth = MockFirebaseAuth();
    user = MockUser();
    when(() => user.uid).thenReturn(tUid);
    when(() => auth.currentUser).thenReturn(user);
    datasource = BillRemoteDatasourceImpl(auth: auth, firestore: firestore);
  });

  group('getBills', () {
    test('returns [] jika belum ada dokumen', () async {
      expect(await datasource.getBills(), isEmpty);
    });

    test('returns [] jika uid null (belum login)', () async {
      when(() => auth.currentUser).thenReturn(null);
      expect(await datasource.getBills(), isEmpty);
    });

    test('returns semua model, docId → cloudId', () async {
      await firestore
          .collection('users')
          .doc(tUid)
          .collection('bills')
          .doc('bill-123')
          .set(tModel.toFirestore());

      final result = await datasource.getBills();

      expect(result, hasLength(1));
      expect(result.first.cloudId, 'bill-123');
      expect(result.first.name, 'Kos Bulanan');
      expect(result.first.estimatedAmount, 750000);
      expect(result.first.category, 'Sewa');
      expect(result.first.status, BillStatus.active);
      expect(result.first.recurrence, Recurrence.monthly);
      expect(result.first.dueDate, tModel.dueDate);
    });
  });

  // Query di-mock: fake_cloud_firestore mengabaikan `Source`.
  group('tarikan dijawab server', () {
    test('get dipanggil dengan Source.server', () async {
      final k = MockKoleksiFirestore();
      await BillRemoteDatasourceImpl(
        auth: auth,
        firestore: k.firestore,
      ).getBills();
      final opsi =
          verify(() => k.koleksi.get(captureAny())).captured.single
              as GetOptions?;
      expect(opsi?.source, Source.server);
    });

    test('server tidak terjangkau → melempar, bukan daftar kosong', () async {
      final k = MockKoleksiFirestore();
      when(
        () => k.koleksi.get(any()),
      ).thenThrow(FirebaseException(plugin: 'x', code: 'unavailable'));
      await expectLater(
        BillRemoteDatasourceImpl(auth: auth, firestore: k.firestore).getBills(),
        throwsA(anything),
      );
    });
  });
}
