import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

class SplitRemoteDoc {
  const SplitRemoteDoc(
    this.id,
    this.data, {
    this.serverUpdatedAt,
    this.snapshot,
  });
  final String id;
  final Map<String, dynamic> data;

  /// Snapshot asli dokumen dari server — dipakai `fetchChangedSince` sebagai
  /// kursor (`startAfterDocument`), jadi nilai `serverUpdatedAt` terbawa persis
  /// sampai nanodetik. Null untuk objek buatan tangan (mis. di test).
  final DocumentSnapshot? snapshot;

  /// V5 — timestamp SERVER (disisipkan `SyncDispatcher`); null untuk dokumen
  /// tanpa field, termasuk tulisan klien sah yang masih pending di SDK
  /// (`serverTimestamp()` belum diisi server). Dipakai PERSIS sebagai
  /// kursor — memotongnya ke ms bisa membuat dokumen terakhir terambil ulang
  /// tanpa akhir (nanodetik > ms terpotong).
  final Timestamp? serverUpdatedAt;
  int? get serverUpdatedAtMs => serverUpdatedAt?.millisecondsSinceEpoch;
}

abstract class SplitRemoteDatasource {
  /// K5c — satu halaman `users/{uid}/splits`, `orderBy(FieldPath.documentId)`
  /// (urutan stabil, tanpa index komposit; BUKAN `updatedAt` — dokumen yang
  /// berubah selama paginasi akan bergeser halaman dan terlewat).
  Future<List<SplitRemoteDoc>> fetchPage(
    String uid, {
    String? startAfterId,
    int limit = kSplitRestorePageSize,
  });

  /// V5 — tarik bertahap: `serverUpdatedAt >= sinceMs`, urut
  /// `(serverUpdatedAt, documentId)`, kursor = dokumen terakhir halaman
  /// sebelumnya. Index field tunggal bawaan cukup (documentId implisit).
  Future<List<SplitRemoteDoc>> fetchChangedSince(
    String uid, {
    required int sinceMs,
    SplitRemoteDoc? after,
    int limit = kSplitRestorePageSize,
  });
}

class SplitRemoteDatasourceImpl implements SplitRemoteDatasource {
  SplitRemoteDatasourceImpl(this._firestore);
  final FirebaseFirestore _firestore;

  @override
  Future<List<SplitRemoteDoc>> fetchPage(
    String uid, {
    String? startAfterId,
    int limit = kSplitRestorePageSize,
  }) async {
    // Bentuk ini setara `startAfter([id])` di Firestore asli. Dipilih karena
    // fake_cloud_firestore 4.1.1 tak mendukung kursor `FieldPath.documentId`
    // dan menerapkan `limit` sesuai urutan builder — maka `limit` dipanggil
    // TERAKHIR, sesudah kursor.
    Query<Map<String, dynamic>> q = _firestore
        .collection('users')
        .doc(uid)
        .collection('splits')
        .orderBy(FieldPath.documentId);
    if (startAfterId != null) {
      q = q.where(FieldPath.documentId, isGreaterThan: startAfterId);
    }
    return _ambil(q.limit(limit));
  }

  @override
  Future<List<SplitRemoteDoc>> fetchChangedSince(
    String uid, {
    required int sinceMs,
    SplitRemoteDoc? after,
    int limit = kSplitRestorePageSize,
  }) {
    // `limit` dipanggil TERAKHIR, sesudah kursor (alasan sama dengan
    // `fetchPage`: fake_cloud_firestore 4.1.1 menerapkan `limit` sesuai urutan
    // builder; Firestore asli tak peduli urutan).
    Query<Map<String, dynamic>> q = _firestore
        .collection('users')
        .doc(uid)
        .collection('splits')
        .where(
          'serverUpdatedAt',
          isGreaterThanOrEqualTo: Timestamp.fromMillisecondsSinceEpoch(sinceMs),
        )
        .orderBy('serverUpdatedAt')
        .orderBy(FieldPath.documentId);
    if (after != null) {
      final snapshot = after.snapshot;
      if (snapshot != null) {
        q = q.startAfterDocument(snapshot);
      } else {
        // Cadangan: cabang ini tidak teruji di fake (kursor `documentId`
        // tak didukung) dan praktis tak dipakai Task 13, karena kursor =
        // `halaman.last` yang selalu membawa snapshot.
        q = q.startAfter([after.serverUpdatedAt, after.id]);
      }
    }
    return _ambil(q.limit(limit));
  }

  /// `Source.server`: restore tak boleh menganggap cache lokal SDK (bisa
  /// sebagian) sebagai keadaan cloud yang lengkap.
  Future<List<SplitRemoteDoc>> _ambil(Query<Map<String, dynamic>> q) async {
    final snap = await q.get(const GetOptions(source: Source.server));
    return [
      for (final d in snap.docs)
        SplitRemoteDoc(
          d.id,
          d.data(),
          snapshot: d,
          serverUpdatedAt: switch (d.data()['serverUpdatedAt']) {
            final Timestamp ts => ts,
            _ => null,
          },
        ),
    ];
  }
}
