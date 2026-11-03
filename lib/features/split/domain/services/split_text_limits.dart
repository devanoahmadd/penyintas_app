import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:penyintas_app/core/constants/profile_constants.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// V7 — karakter yang tak pernah sah di teks pengguna (pola UTS #39 /
/// validasi input OWASP): kontrol C0/C1 (termasuk tab & baris baru),
/// U+2028/U+2029, pengendali arah (bisa membalik tampilan nominal di teks
/// yang dikirim ke grup), lebar-nol tak terlihat, soft hyphen. ZWJ/ZWNJ &
/// selektor variasi SENGAJA boleh — bagian sah emoji & aksara.
final _terlarang = RegExp(
  r'[\x00-\x1F\x7F-\x9F\xAD\u061C\u200B\u200E\u200F\u2028\u2029\u202A-\u202E\u2060\u2066-\u2069\uFEFF]',
);
final _spasi = RegExp(r'\s+');
final _penghubung = RegExp(r'[\u200C\u200D\uFE0E\uFE0F]');

bool hasForbiddenChars(String s) => _terlarang.hasMatch(s);

String stripForbiddenChars(String s) => s.replaceAll(_terlarang, '');

/// V7 — trim + rapatkan setiap deret spasi jadi satu. Teks pengguna (nama,
/// item, judul) SELALU disimpan dalam bentuk ini; codec mewajibkannya.
String cleanText(String s) => s.trim().replaceAll(_spasi, ' ');

/// Batas teks C2: lolos HANYA bila tanpa karakter terlarang (V7), ≤
/// [maxGraphemes] grapheme, DAN ≤ [maxBytes] byte UTF-8. Byte UTF-8 ≥ unit
/// UTF-16 ≥ code point, jadi apa pun satuan `string.size()` rules, teks yang
/// lolos di sini pasti lolos rules (klien-sah ⊆ rules-sah).
bool fitsTextLimit(
  String s, {
  required int maxGraphemes,
  required int maxBytes,
}) {
  if (hasForbiddenChars(s)) return false;
  return s.characters.length <= maxGraphemes &&
      utf8.encode(s).length <= maxBytes;
}

bool fitsParticipantName(String s) => fitsTextLimit(
  s,
  maxGraphemes: kSplitNameMaxGraphemes,
  maxBytes: kSplitNameMaxBytes,
);

bool fitsItemName(String s) => fitsTextLimit(
  s,
  maxGraphemes: kSplitItemNameMaxGraphemes,
  maxBytes: kSplitItemNameMaxBytes,
);

bool fitsTitle(String s) => fitsTextLimit(
  s,
  maxGraphemes: kSplitTitleMaxGraphemes,
  maxBytes: kSplitTitleMaxBytes,
);

bool fitsMeName(String s) => fitsTextLimit(
  s,
  maxGraphemes: kDisplayNameMax,
  maxBytes: kSplitMeNameMaxBytes,
);

/// Kunci pembanding nama KANONIK (S-D2, V7): `cleanText` → buang ZWJ/ZWNJ/
/// selektor variasi → huruf kecil. "Raka  K", "raka k", "Ra\u200Dka K" sama.
/// NFC SENGAJA dilewati (keputusan pemilik repo 2026-10-13, risiko diterima).
String nameKey(String s) =>
    cleanText(s).replaceAll(_penghubung, '').toLowerCase();

/// P3 + C2 + V7 — `displayName` → `meName` snapshot. Dilakukan WRITER, bukan
/// codec. Baris baru → spasi; karakter terlarang dibuang; potong per GRAPHEME (`characters.take`, BUKAN
/// `substring` yang bisa membelah pasangan surrogate menjadi UTF-16 rusak
/// yang ditolak Firestore); buang grapheme terakhir sampai ≤ 320 byte;
/// kosong → null.
String? normalizeMeName(String? displayName) {
  if (displayName == null) return null;
  // Baris baru → spasi DULU, baru karakter terlarang dibuang (V7) — dibuang,
  // bukan ditolak: displayName dari Google sign-in bisa memuatnya.
  final satuBaris = cleanText(
    stripForbiddenChars(
      displayName.replaceAll(RegExp(r'[\r\n\u2028\u2029]+'), ' '),
    ),
  );
  if (satuBaris.isEmpty) return null;
  var g = satuBaris.characters.take(kDisplayNameMax);
  while (utf8.encode(g.string).length > kSplitMeNameMaxBytes) {
    g = g.skipLast(1);
  }
  final hasil = g.string.trim();
  return hasil.isEmpty ? null : hasil;
}
