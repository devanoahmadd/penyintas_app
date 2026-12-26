import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/report/data/datasources/report_remote_datasource.dart';

import '../../../../helpers/firestore_doc_mock.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Functions extends Mock implements FirebaseFunctions {}

class _Callable extends Mock implements HttpsCallable {}

class _Hasil extends Mock implements HttpsCallableResult<dynamic> {}

void main() {
  late _Auth auth;
  late _Functions functions;
  late _Callable callable;
  late FakeFirebaseFirestore firestore;
  const path = 'users/u1/insights/2026-09';

  setUp(() {
    auth = _Auth();
    final user = _User();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    functions = _Functions();
    callable = _Callable();
    final hasil = _Hasil();
    when(() => hasil.data).thenReturn({
      'insights': ['baru'],
      'savingTip': 'tip',
    });
    when(() => functions.httpsCallable(any())).thenReturn(callable);
    when(() => callable.call<dynamic>(any())).thenAnswer((_) async => hasil);
    firestore = FakeFirebaseFirestore();
  });

  Future<(List<String>, String?)> ambil(FirebaseFirestore fs) =>
      ReportRemoteDatasourceImpl(
            functions: functions,
            firestore: fs,
            auth: auth,
            cacheTimeout: const Duration(milliseconds: 20),
          )
          .getAiInsights(
            reportData: const {'month': '2026-09'},
            settingsData: const {},
          )
          .timeout(const Duration(seconds: 2));

  test('hasil baru dikembalikan dan tidak ada tulisan ke insights/', () async {
    // Rules melarang tulisan klien; `generateInsight` sudah menyimpannya.
    final (isi, tip) = await ambil(firestore);
    expect(isi, ['baru']);
    expect(tip, 'tip');
    expect((await firestore.doc(path).get()).exists, isFalse);
  });

  for (final (nama, baca)
      in <(String, Future<DocumentSnapshot<Map<String, dynamic>>> Function())>[
        ('macet', () => Completer<Never>().future),
        (
          'galat',
          () async => throw FirebaseException(plugin: 'x', code: 'unavailable'),
        ),
      ]) {
    test('cache $nama → callable tetap dipanggil', () async {
      final m = dokumenTunggal(cuplikan(null));
      when(() => m.firestore.doc(any())).thenReturn(m.doc);
      when(() => m.doc.get(any())).thenAnswer((_) => baca());
      when(() => m.doc.get()).thenAnswer((_) => baca());
      expect((await ambil(m.firestore)).$1, ['baru']);
    });
  }

  test('cache kurang dari 24 jam → callable tidak dipanggil', () async {
    await firestore.doc(path).set({
      'insights': ['lama'],
      'savingTip': null,
      'cachedAt': Timestamp.now(),
    });
    expect((await ambil(firestore)).$1, ['lama']);
    verifyNever(() => callable.call<dynamic>(any()));
  });

  test('cache lebih dari 24 jam → callable dipanggil', () async {
    await firestore.doc(path).set({
      'insights': ['lama'],
      'cachedAt': Timestamp.fromDate(
        DateTime.now().subtract(const Duration(hours: 25)),
      ),
    });
    expect((await ambil(firestore)).$1, ['baru']);
  });
}
