import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_remote_datasource.dart';

import '../../../../helpers/firestore_doc_mock.dart';

void main() {
  test('get dipanggil dengan Source.server; galatnya diteruskan', () async {
    final m = MockKoleksiFirestore();
    final putus = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    when(() => m.koleksi.get(any())).thenThrow(putus);
    when(() => m.koleksi.get()).thenThrow(putus);
    await expectLater(
      CategoryRemoteDatasourceImpl(firestore: m.firestore).getCategories('u1'),
      throwsA(putus),
    );
    final opsi =
        verify(() => m.koleksi.get(captureAny())).captured.single
            as GetOptions?;
    expect(opsi?.source, Source.server);
  });
}
