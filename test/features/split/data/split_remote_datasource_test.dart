import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/data/datasources/split_remote_datasource.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';

import '../split_test_fixtures.dart';

void main() {
  late FakeFirebaseFirestore fs;
  late SplitRemoteDatasourceImpl ds;

  setUp(() {
    fs = FakeFirebaseFirestore();
    ds = SplitRemoteDatasourceImpl(fs);
  });

  Future<void> buat(String id, int updatedAt) =>
      fs.doc('users/u1/splits/$id').set({'id': id, 'updatedAt': updatedAt});

  test('T9.19 · urut documentId, BUKAN updatedAt (K5c)', () async {
    await buat('a', 3);
    await buat('b', 2);
    await buat('c', 1);
    expect((await ds.fetchPage('u1', limit: 3)).map((d) => d.id), [
      'a',
      'b',
      'c',
    ]);
  });

  test(
    'T9.20 · paginasi startAfter: 5 dokumen, limit 2 → [a,b] [c,d] [e]',
    () async {
      for (final id in ['a', 'b', 'c', 'd', 'e']) {
        await buat(id, 0);
      }
      final h1 = await ds.fetchPage('u1', limit: 2);
      final h2 = await ds.fetchPage('u1', startAfterId: h1.last.id, limit: 2);
      final h3 = await ds.fetchPage('u1', startAfterId: h2.last.id, limit: 2);
      expect([h1, h2, h3].map((h) => h.map((d) => d.id).toList()), [
        ['a', 'b'],
        ['c', 'd'],
        ['e'],
      ]);
    },
  );

  test(
    'T9.21 · dokumen yang berubah di tengah paginasi tak terlewat',
    () async {
      for (final id in ['a', 'b', 'c']) {
        await buat(id, 10);
      }
      final h1 = await ds.fetchPage('u1', limit: 2);
      await buat(
        'c',
        0,
      ); // berubah — di urutan updatedAt ia "melompat" ke depan
      final h2 = await ds.fetchPage('u1', startAfterId: h1.last.id, limit: 2);
      expect([...h1, ...h2].map((d) => d.id).toSet(), {'a', 'b', 'c'});
    },
  );

  test('T9.22 · hanya koleksi milik uid itu', () async {
    await buat('a', 1);
    await fs.doc('users/u2/splits/z').set({'id': 'z'});
    expect((await ds.fetchPage('u1')).map((d) => d.id), ['a']);
  });

  Future<void> buatTs(String id, int ms) => fs.doc('users/u1/splits/$id').set({
    'id': id,
    'serverUpdatedAt': Timestamp.fromMillisecondsSinceEpoch(ms),
  });

  test(
    'T9.23 · V5 fetchChangedSince: hanya serverUpdatedAt ≥ since, urut (ts, id), kursor = dokumen terakhir',
    () async {
      await buatTs('lama', 1000);
      await buatTs('b', 3000);
      await buatTs('a', 3000); // ts seri → urut id
      await buatTs('c', 5000);
      await buatTs('d', 7000);
      final h1 = await ds.fetchChangedSince('u1', sinceMs: 3000, limit: 2);
      expect(h1.map((d) => d.id), ['a', 'b']);
      final h2 = await ds.fetchChangedSince(
        'u1',
        sinceMs: 3000,
        after: h1.last,
        limit: 2,
      );
      expect(h2.map((d) => d.id), ['c', 'd']);
      final h3 = await ds.fetchChangedSince(
        'u1',
        sinceMs: 3000,
        after: h2.last,
        limit: 2,
      );
      expect(h3, isEmpty);
    },
  );

  test(
    'T9.24 · SplitRemoteDoc membawa serverUpdatedAt; fromFirestore mengabaikannya',
    () async {
      final m = splitRata(id: 's1');
      await fs.doc('users/u1/splits/s1').set({
        ...m.toFirestore(),
        'serverUpdatedAt': Timestamp.fromMillisecondsSinceEpoch(4200),
      });
      final doc = (await ds.fetchPage('u1')).single;
      expect(doc.serverUpdatedAtMs, 4200);
      expect(
        SplitModel.fromFirestore(doc.id, doc.data)!.payloadState,
        SplitPayloadState.ok,
      );
    },
  );

  // ── Tambahan hasil sabotase ──

  test(
    'T9.S10 · fetchPage memakai uid yang diminta (u2 → hanya miliknya)',
    () async {
      await buat('a', 1);
      await fs.doc('users/u2/splits/z').set({'id': 'z'});
      expect((await ds.fetchPage('u2')).map((d) => d.id), ['z']);
    },
  );

  test(
    'T9.S11 · serverUpdatedAt null bila field tak ada atau bukan Timestamp',
    () async {
      await buat('a', 1);
      await fs.doc('users/u1/splits/b').set({
        'id': 'b',
        'serverUpdatedAt': 123,
      });
      final docs = await ds.fetchPage('u1');
      expect(docs.map((d) => d.id), ['a', 'b']);
      expect(docs.map((d) => d.serverUpdatedAt), [null, null]);
      expect(docs.map((d) => d.serverUpdatedAtMs), [null, null]);
    },
  );
}
