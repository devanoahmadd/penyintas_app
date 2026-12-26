import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';

/// Id dokumen di bawah [collectionPath] (`users/{uid}/goals`) yang masih punya
/// item antrean. Dipanggil di DALAM transaksi penulisan hasil tarikan.
Future<Set<String>> pendingDocIds(AppDatabase db, String collectionPath) async {
  final awalan = '$collectionPath/';
  final q = db.selectOnly(db.syncQueue)
    ..addColumns([db.syncQueue.collectionPath])
    ..where(db.syncQueue.collectionPath.like('$awalan%'));
  final paths = await q.map((r) => r.read(db.syncQueue.collectionPath)!).get();
  // LIKE menganggap `_` wildcard dan tidak membedakan huruf besar, jadi
  // hasilnya disaring lagi di sini.
  return {
    for (final p in paths)
      if (p.startsWith(awalan)) p.substring(awalan.length),
  };
}
