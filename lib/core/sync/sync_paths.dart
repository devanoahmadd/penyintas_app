final _splitDoc = RegExp(r'^users/[^/]+/splits/[^/]+$');
final _txDoc = RegExp(r'^users/[^/]+/transactions/([^/]+)$');

/// V5 — hanya dokumen split, bukan transaksi tertautnya. `SyncDispatcher`
/// memberinya `serverUpdatedAt`; berbeda dari transaksi, dokumennya benar-benar
/// dihapus.
bool isSplitDocPath(String path) => _splitDoc.hasMatch(path);

/// P1 — `users/{uid}/transactions/{txId}` → `txId`; path lain → null.
String? transactionIdFromSyncPath(String path) =>
    _txDoc.firstMatch(path)?.group(1);

final _streakDoc = RegExp(r'^users/[^/]+/streak_marks/(\d+)$');
final _challengeDoc = RegExp(r'^users/[^/]+/challenges/(\d+)$');

/// `users/{uid}/streak_marks/{dayKey}` → `dayKey`; path lain → null.
int? streakDayKeyFromSyncPath(String path) => _kunci(_streakDoc, path);

/// `users/{uid}/challenges/{weekKey}` → `weekKey`; path lain → null.
int? challengeWeekKeyFromSyncPath(String path) => _kunci(_challengeDoc, path);

int? _kunci(RegExp pola, String path) =>
    int.tryParse(pola.firstMatch(path)?.group(1) ?? '');

/// #252 — bukan path dokumen penuh: placeholder `{uid}` yang tak terisi, path
/// koleksi (segmen ganjil), atau segmen kosong.
bool isMalformedSyncPath(String path) {
  final segments = path.split('/');
  return path.contains('{') ||
      segments.length.isOdd ||
      segments.any((s) => s.isEmpty);
}
