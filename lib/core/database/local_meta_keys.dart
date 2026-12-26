/// Kunci tabel `LocalMeta` (A3 Rev 12). Satu tempat — salah ketik kunci =
/// pemilik/watermark tak pernah terbaca.
library;

/// V1 — uid pemilik isi database (`DataOwnerGuard`, Task 14A).
const kLocalMetaOwnerUid = 'owner_uid';

/// Uid yang datanya sudah disapu tetapi mungkin belum `signOut`. Ditulis di
/// dalam transaksi sapuan; diselesaikan `PendingExit` saat app dibuka.
const kLocalMetaSignOutPendingUid = 'sign_out_pending_uid';

/// V5 — watermark restore split: epoch ms `serverUpdatedAt` terbesar (Task 14).
const kLocalMetaSplitRestoreMark = 'split_restore_mark';

/// Sakelar notifikasi (`true`/`false`), salinan `settings/notifications`.
const kLocalMetaPushEnabled = 'push_enabled';
