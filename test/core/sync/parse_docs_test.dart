import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/sync/parse_docs.dart';

void main() {
  final galat = <Object>[];
  setUp(galat.clear);

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> docs([
    List<String> ids = const ['a', 'b', 'c'],
  ]) async {
    final fs = FakeFirebaseFirestore();
    for (final id in ids) {
      await fs.doc('users/u1/categories/$id').set({'isi': 'RAHASIA'});
    }
    return (await fs.collection('users/u1/categories').get()).docs;
  }

  test('satu dokumen rusak dilewati, sisanya kembali', () async {
    final hasil = parseDocs(
      await docs(),
      (id, _) => id == 'b' ? throw StateError('x') : id,
      label: 'categories',
      logIds: false,
      recordError: (e, _) => galat.add(e),
    );
    expect(hasil, ['a', 'c']);
    expect(galat, hasLength(1));
  });

  test('parse menerima isi dokumennya', () async {
    expect(
      parseDocs(
        await docs(['a']),
        (_, data) => data['isi'],
        label: 'categories',
        logIds: false,
      ),
      ['RAHASIA'],
    );
  });

  test('catatan tidak memuat isi; ID hanya bila logIds', () async {
    for (final logIds in [true, false]) {
      galat.clear();
      parseDocs<String>(
        await docs(['slug-saya']),
        (_, _) => throw const FormatException('RAHASIA'),
        label: 'categories',
        logIds: logIds,
        recordError: (e, _) => galat.add(e),
      );
      final catatan = '${galat.single}';
      expect(
        catatan,
        allOf(contains('categories'), contains('FormatException')),
      );
      expect(catatan, isNot(contains('RAHASIA')));
      expect(catatan.contains('slug-saya'), logIds);
    }
  });
}
