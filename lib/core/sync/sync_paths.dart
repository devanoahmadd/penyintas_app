import 'package:penyintas_app/core/constants/split_link.dart';

final _splitDoc = RegExp(r'^users/[^/]+/splits/[^/]+$');
final _splitTxDoc = RegExp(
  '^users/[^/]+/transactions/${RegExp.escape(kSplitTxIdPrefix)}[^/]+\$',
);
final _txDoc = RegExp(r'^users/[^/]+/transactions/([^/]+)$');

/// V5 — hanya dokumen split (bukan transaksi tertaut): penerima
/// `serverUpdatedAt` dari `SyncDispatcher`.
bool isSplitDocPath(String path) => _splitDoc.hasMatch(path);

/// K2c — path yang dikecualikan dari TTL 7 hari dan hanya mengenal
/// `invalid-argument` sebagai galat permanen (§6.4e).
bool isSplitSyncPath(String path) =>
    _splitDoc.hasMatch(path) || _splitTxDoc.hasMatch(path);

/// P1 — `users/{uid}/transactions/{txId}` → `txId`; path lain → null.
String? transactionIdFromSyncPath(String path) =>
    _txDoc.firstMatch(path)?.group(1);
