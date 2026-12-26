import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/models/budget_settings_model.dart';

import '../../../../helpers/firestore_doc_mock.dart';

class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

void main() {
  late FakeFirebaseFirestore firestore;
  late MockFirebaseAuth auth;
  late MockUser user;
  late BudgetRemoteDatasourceImpl datasource;

  const tUid = 'uid-test';

  final tModel = BudgetSettingsModel(
    monthlyIncome: 3000000,
    paymentDate: 25,
    otherFixedExpense: 800000,
    emergencyFundPct: 0.10,
    createdAt: DateTime(2026, 5, 8),
  );

  setUp(() {
    firestore = FakeFirebaseFirestore();
    auth = MockFirebaseAuth();
    user = MockUser();
    when(() => user.uid).thenReturn(tUid);
    when(() => auth.currentUser).thenReturn(user);
    datasource = BudgetRemoteDatasourceImpl(auth: auth, firestore: firestore);
  });

  group('getBudgetSettings', () {
    test('returns null jika dokumen tidak ada', () async {
      final result = await datasource.getBudgetSettings();
      expect(result, isNull);
    });

    // Dulu null. null berarti "server menjawab: tidak ada", jadi membuka form
    // onboarding kosong untuk akun yang datanya belum pernah ditanyakan.
    test('uid null → melempar AuthException, bukan null', () async {
      when(() => auth.currentUser).thenReturn(null);
      await expectLater(
        datasource.getBudgetSettings(),
        throwsA(isA<AuthException>()),
      );
    });

    test('membaca dari server, bukan cache', () async {
      final m = dokumenTunggal(cuplikan(null));
      await BudgetRemoteDatasourceImpl(
        auth: auth,
        firestore: m.firestore,
      ).getBudgetSettings();
      final opsi =
          verify(() => m.doc.get(captureAny())).captured.single as GetOptions?;
      expect(opsi?.source, Source.server);
    });

    test('returns model jika dokumen ada', () async {
      await firestore
          .collection('users')
          .doc(tUid)
          .collection('budget_settings')
          .doc('current')
          .set(tModel.toFirestore());

      final result = await datasource.getBudgetSettings();

      expect(result, isNotNull);
      expect(result!.monthlyIncome, 3000000);
      expect(result.paymentDate, 25);
      expect(result.otherFixedExpense, 800000);
      expect(result.emergencyFundPct, 0.10);
      expect(result.createdAt, DateTime(2026, 5, 8));
    });
  });

  test('getBudgetLimits: Source.server; galatnya diteruskan', () async {
    final m = MockKoleksiFirestore();
    final putus = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    when(() => m.koleksi.get(any())).thenThrow(putus);
    when(() => m.koleksi.get()).thenThrow(putus);
    await expectLater(
      BudgetRemoteDatasourceImpl(
        auth: auth,
        firestore: m.firestore,
      ).getBudgetLimits('u1'),
      throwsA(putus),
    );
    final opsi =
        verify(() => m.koleksi.get(captureAny())).captured.single
            as GetOptions?;
    expect(opsi?.source, Source.server);
  });
}
