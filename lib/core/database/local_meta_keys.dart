/// Kunci tabel `LocalMeta` (A3 Rev 12). Satu tempat — salah ketik kunci =
/// pemilik/watermark tak pernah terbaca.
library;

/// V1 — uid pemilik isi database (`DataOwnerGuard`, Task 14A).
const kLocalMetaOwnerUid = 'owner_uid';

/// V5 — watermark restore split: epoch ms `serverUpdatedAt` terbesar (Task 14).
const kLocalMetaSplitRestoreMark = 'split_restore_mark';
