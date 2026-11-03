import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/constants/profile_constants.dart';
import 'package:penyintas_app/features/split/domain/services/split_day_key.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

// Keluarga (4 emoji + 3 ZWJ) = 7 code point, 11 unit UTF-16, 25 byte UTF-8, SATU grapheme.
const _keluarga = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}';

// Satu emoji = 4 byte UTF-8, 2 unit UTF-16, 1 grapheme.
const _emoji = '\u{1F600}';

bool _tanpaSurrogateYatim(String s) =>
    s.runes.every((r) => r < 0xD800 || r > 0xDFFF);

void main() {
  group('fitsTextLimit (C2)', () {
    test('T2.2 · judul ASCII 60 lolos, 61 ditolak (batas grapheme)', () {
      expect(fitsTitle('a' * 60), isTrue);
      expect(fitsTitle('a' * 61), isFalse);
    });

    test(
      'T2.3 · emoji ZWJ: tepat 240 byte lolos, 241 ditolak (batas byte)',
      () {
        final judul =
            _keluarga * 9 + 'a' * 15; // 225 + 15 = 240 byte, 24 grapheme
        expect(utf8.encode(judul).length, 240);
        expect(fitsTitle(judul), isTrue);
        expect(fitsTitle('${judul}b'), isFalse);
      },
    );

    test('T2.4 · zalgo: 2 grapheme 240 byte lolos, 242 byte ditolak', () {
      final zalgo = 'a${'\u0301' * 119}b'; // 1 + 238 + 1 = 240 byte
      expect(zalgo.characters.length, 2);
      expect(fitsTitle(zalgo), isTrue);
      expect(fitsTitle('a${'\u0301' * 120}b'), isFalse);
    });

    test('T2.5 · baris baru selalu ditolak', () {
      expect(fitsParticipantName('Ra\nka'), isFalse);
      expect(fitsItemName('es\rteh'), isFalse);
    });

    test('T2.6 · nama peserta 5 grapheme tapi 125 byte ditolak', () {
      expect(fitsParticipantName('a' * 30), isTrue);
      expect(fitsParticipantName(_keluarga * 5), isFalse);
    });

    test(
      'T2.21 · fitsMeName: tepat kSplitMeNameMaxBytes (320) byte lolos, 321 ditolak — byte ≠ panjang string',
      () {
        // 12 keluarga (300 byte) + 5 emoji (20 byte) = 320 byte tetapi hanya
        // 17 grapheme / 142 unit UTF-16: yang menolak 321 HANYA batas byte.
        final tepat = _keluarga * 12 + _emoji * 5;
        expect(utf8.encode(tepat).length, kSplitMeNameMaxBytes);
        expect(tepat.characters.length, 17);
        expect(tepat.length, lessThan(kSplitMeNameMaxBytes));
        expect(fitsMeName(tepat), isTrue);

        final lebih = '${tepat}a';
        expect(utf8.encode(lebih).length, kSplitMeNameMaxBytes + 1);
        expect(lebih.characters.length, lessThan(kDisplayNameMax));
        expect(fitsMeName(lebih), isFalse);

        // Huruf ber-aksen (2 byte/grapheme): byte 160 ≠ panjang 80.
        expect(utf8.encode('\u00E9' * 80).length, 160);
        expect(fitsMeName('\u00E9' * 80), isTrue);
      },
    );

    test(
      'T2.22 · fitsMeName: tepat kDisplayNameMax (80) grapheme lolos, 81 ditolak',
      () {
        expect(fitsMeName('a' * kDisplayNameMax), isTrue);
        expect(fitsMeName('a' * (kDisplayNameMax + 1)), isFalse);
        // 81 grapheme ber-aksen: hanya 162 byte, jadi yang menolak = grapheme.
        expect(fitsMeName('\u00E9' * (kDisplayNameMax + 1)), isFalse);
        // 80 emoji = 320 byte = batas byte SEKALIGUS batas grapheme.
        expect(fitsMeName(_emoji * kDisplayNameMax), isTrue);
        expect(fitsMeName(_emoji * (kDisplayNameMax + 1)), isFalse);
      },
    );

    test(
      'T2.23 · fitsParticipantName: tepat kSplitNameMaxGraphemes (30) grapheme lolos, 31 ditolak — emoji majemuk = 1 grapheme',
      () {
        expect(fitsParticipantName('a' * kSplitNameMaxGraphemes), isTrue);
        expect(
          fitsParticipantName('a' * (kSplitNameMaxGraphemes + 1)),
          isFalse,
        );

        // Keluarga = 1 grapheme tetapi 11 unit UTF-16: 1 + 29 = 30 grapheme
        // (panjang string 40) harus lolos; 1 + 30 = 31 grapheme ditolak.
        final tigaPuluh = _keluarga + 'a' * (kSplitNameMaxGraphemes - 1);
        expect(tigaPuluh.characters.length, kSplitNameMaxGraphemes);
        expect(tigaPuluh.length, greaterThan(kSplitNameMaxGraphemes));
        expect(
          utf8.encode(tigaPuluh).length,
          lessThanOrEqualTo(kSplitNameMaxBytes),
        );
        expect(fitsParticipantName(tigaPuluh), isTrue);

        final tigaPuluhSatu = _keluarga + 'a' * kSplitNameMaxGraphemes;
        expect(tigaPuluhSatu.characters.length, kSplitNameMaxGraphemes + 1);
        expect(
          utf8.encode(tigaPuluhSatu).length,
          lessThanOrEqualTo(kSplitNameMaxBytes),
        );
        expect(fitsParticipantName(tigaPuluhSatu), isFalse);

        // Huruf ber-aksen (2 byte): 30 → 60 byte lolos, 31 → 62 byte ditolak.
        expect(fitsParticipantName('\u00E9' * kSplitNameMaxGraphemes), isTrue);
        expect(
          fitsParticipantName('\u00E9' * (kSplitNameMaxGraphemes + 1)),
          isFalse,
        );
      },
    );
  });

  group('normalizeMeName (P3, C2)', () {
    test('T2.7 · potong per GRAPHEME — tanpa surrogate yatim', () {
      final hasil = normalizeMeName('a${'😀' * 100}')!;
      expect(
        hasil.characters.length,
        kDisplayNameMax,
      ); // 'a' + 79 emoji = 317 byte
      expect(_tanpaSurrogateYatim(hasil), isTrue);
      expect(
        utf8.encode(hasil).length,
        lessThanOrEqualTo(kSplitMeNameMaxBytes),
      );
    });

    test(
      'T2.8 · lebih dari 320 byte → buang grapheme terakhir sampai muat',
      () {
        final hasil = normalizeMeName('a${_keluarga * 100}')!;
        // 'a' + 12 keluarga = 301 byte; 13 keluarga = 326 > 320.
        expect(hasil.characters.length, 13);
        expect(utf8.encode(hasil).length, 301);
      },
    );

    test('T2.9 · baris baru jadi spasi, kosong jadi null', () {
      expect(normalizeMeName('Dev\nano'), 'Dev ano');
      expect(normalizeMeName('  Devano  '), 'Devano');
      expect(normalizeMeName('  \n  '), isNull);
      expect(normalizeMeName(null), isNull);
    });

    test('T2.10 · nameKey = trim + huruf kecil', () {
      expect(nameKey('  RaKa '), 'raka');
    });
  });

  group('V7 — pembersihan & karakter terlarang', () {
    test(
      'T2.15 · kontrol, pengendali arah, lebar-nol, soft hyphen → DITOLAK',
      () {
        for (final buruk in [
          'Ra\tka', // tab (C0)
          'Ra\u0085ka', // NEL (C1)
          'Ra\u2028ka', // line separator
          'Raka\u202E', // RLO — bisa membalik tampilan "Rp …" di teks WA
          'Ra\u2066ka', // LRI
          'Ra\u200Bka', // zero width space
          'Ra\uFEFFka', // BOM / ZWNBSP
          'Ra\u00ADka', // soft hyphen
        ]) {
          expect(
            hasForbiddenChars(buruk),
            isTrue,
            reason: buruk.runes.toString(),
          );
          expect(
            fitsParticipantName(buruk),
            isFalse,
            reason: buruk.runes.toString(),
          );
        }
      },
    );

    test('T2.16 · ZWJ/ZWNJ & selektor variasi BOLEH (emoji & aksara sah)', () {
      expect(hasForbiddenChars(_keluarga), isFalse);
      expect(hasForbiddenChars('\u2764\uFE0F'), isFalse); // ❤️
      expect(fitsParticipantName('Dina $_keluarga'), isTrue);
    });

    test(
      'T2.17 · cleanText merapatkan spasi; nameKey kanonik (spasi & ZWJ tak membedakan)',
      () {
        expect(cleanText('  Raka   K  '), 'Raka K');
        expect(nameKey('Raka  K'), nameKey('raka k'));
        expect(nameKey('Ra\u200Dka'), 'raka');
        expect(stripForbiddenChars('De\u202Evano\u200B'), 'Devano');
      },
    );

    test(
      'T2.18 · normalizeMeName membuang karakter terlarang (displayName Google bisa memuatnya)',
      () {
        expect(normalizeMeName('\u202EDevano\u200B  Ahmad'), 'Devano Ahmad');
        expect(normalizeMeName('\u200B\u200B'), isNull);
      },
    );

    // T2.15 hanya mencontohkan sebagian kelas terlarang. Satu test per karakter
    // sisanya, supaya menghapus SATU karakter dari regex membuat TEPAT test
    // karakter itu merah.
    const sisaTerlarang = <(String, String)>[
      ('\u007F', 'DEL'),
      ('\u061C', 'Arabic Letter Mark'),
      ('\u200E', 'LRM'),
      ('\u200F', 'RLM'),
      ('\u2029', 'Paragraph Separator'),
      ('\u2060', 'Word Joiner'),
      ('\u202A', 'LRE'),
      ('\u202B', 'RLE'),
      ('\u202C', 'PDF'),
      ('\u202D', 'LRO'),
      ('\u2067', 'RLI'),
      ('\u2068', 'FSI'),
      ('\u2069', 'PDI'),
    ];
    for (final (c, nama) in sisaTerlarang) {
      final kode = c.runes.single
          .toRadixString(16)
          .toUpperCase()
          .padLeft(4, '0');
      test('T2.24 · U+$kode ($nama) ditolak & dibuang', () {
        final buruk = 'Ra${c}ka';
        expect(hasForbiddenChars(buruk), isTrue, reason: 'U+$kode');
        expect(fitsParticipantName(buruk), isFalse, reason: 'U+$kode');
        expect(fitsItemName(buruk), isFalse, reason: 'U+$kode');
        expect(fitsTitle(buruk), isFalse, reason: 'U+$kode');
        expect(fitsMeName(buruk), isFalse, reason: 'U+$kode');
        expect(stripForbiddenChars(buruk), 'Raka', reason: 'U+$kode');
        // Di tepi teks juga tertangkap, dan teks bersih tak ikut tertolak.
        expect(hasForbiddenChars(c), isTrue, reason: 'U+$kode sendirian');
        expect(hasForbiddenChars('Raka'), isFalse);
      });
    }
  });

  test(
    'T2.19 · V20 isValidSplitDayKey: tanggal kalender sah & dalam rentang rules',
    () {
      expect(isValidSplitDayKey(20260924), isTrue);
      expect(isValidSplitDayKey(20240229), isTrue); // kabisat
      expect(isValidSplitDayKey(20260231), isFalse); // 31 Feb
      expect(isValidSplitDayKey(20250229), isFalse); // bukan kabisat
      expect(isValidSplitDayKey(20261300), isFalse);
      expect(isValidSplitDayKey(20191231), isFalse); // < kSplitDayKeyMin
      expect(isValidSplitDayKey(21010101), isFalse); // > kSplitDayKeyMax
    },
  );
}
