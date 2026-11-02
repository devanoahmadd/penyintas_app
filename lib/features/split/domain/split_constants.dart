/// Konstanta fitur Bagi Tagihan (spec §3, §7.3, §5.2, §6.5). Tak boleh ada
/// angka ajaib fitur ini di luar berkas ini.
library;

// ── Payload (§6.3) ──
const kSplitPayloadVersion = 1;
const kSplitCurrency = 'IDR';

// ── Orang & item (§7.3) ──
const kSplitMinPeople = 2;
const kSplitMaxPeople = 20;
const kSplitMaxItems = 100;

// ── Nominal (§3) ──
const kSplitItemAmountMin = 1;
const kSplitItemAmountMax = 100000000;
const kSplitSubtotalMax = 1000000000;
const kSplitGrandTotalMax = 1000000000;
const kSplitBpMax = 4000;

// ── Teks: grapheme (UX) DAN byte UTF-8 (= batas rules) — C2 ──
const kSplitNameMaxGraphemes = 30;
const kSplitNameMaxBytes = 120;
const kSplitItemNameMaxGraphemes = 40;
const kSplitItemNameMaxBytes = 160;
const kSplitTitleMaxGraphemes = 60;
const kSplitTitleMaxBytes = 240;

/// Batas byte `meName`; batas grapheme-nya [kDisplayNameMax] (core).
const kSplitMeNameMaxBytes = 320;

/// P10 — semua terjemahan `split_me` dalam huruf kecil. Nama teman yang sama
/// dengan salah satunya = `duplicateName` (`sameAsYou`), di locale APA PUN,
/// agar ganti bahasa tak memunculkan dua "Me". Dikunci test l10n Task 6.
const kSplitMeNameKeys = {'aku', 'me'};

// ── Tanggal (§7.1 rules, V20) ──
const kSplitDayKeyMin = 20200101;
const kSplitDayKeyMax = 21001231;

// ── Editor & riwayat (S-C1, S-C6) ──
const kSplitBackdateDays = 365;
const kSplitNameSuggestionScan = 50;
const kSplitNameSuggestionMax = 12;

/// E4 — override > 2× atau < ½ subtotal → peringatan `caution` non-blokir.
const kSplitOverrideWarnFactor = 2;

// ── Restore (§6.5 K5c) ──
const kSplitRestorePageSize = 100;

// ── Gambar P1 (S-E2) — tingkat tata letak menurut jumlah penanggung ──
const kSplitPngFullMaxSharers = 8; //     ≤ 8  → Lengkap
const kSplitPngCompactMaxSharers = 14; // 9–14 → Ringkas; 15–20 → Minimal
