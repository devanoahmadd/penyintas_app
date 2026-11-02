/// Penghubung transaksi ↔ split (A3). Tinggal di `core` karena dipakai dua
/// fitur: `split` (menulis) dan `transaction` (jalur K1, chip PATUNGAN, E9,
/// Duplikat disembunyikan).
library;

/// Awalan `txId` transaksi tertaut. UUID v4 tak pernah berawalan ini, jadi
/// awalan adalah penentu jalur yang sah (K1) — bukan kolom `sourceSplitId`,
/// yang bisa hilang di baris versi lama / dangling (E11).
const kSplitTxIdPrefix = 'split_';

bool isSplitTxId(String txId) => txId.startsWith(kSplitTxIdPrefix);

String splitTxIdOf(String splitId) => '$kSplitTxIdPrefix$splitId';
