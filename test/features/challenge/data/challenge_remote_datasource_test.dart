import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_remote_datasource.dart';

import '../../../helpers/firestore_doc_mock.dart';

void main() {
  // Query di-mock: fake_cloud_firestore mengabaikan `Source`.
  group('tarikan dijawab server', () {
    test('get dipanggil dengan Source.server', () async {
      final k = MockKoleksiFirestore();
      await ChallengeRemoteDatasourceImpl(k.firestore).fetchChallenges('u1', 1);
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
        ChallengeRemoteDatasourceImpl(k.firestore).fetchChallenges('u1', 1),
        throwsA(anything),
      );
    });
  });
}
