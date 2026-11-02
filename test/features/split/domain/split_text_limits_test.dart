import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/constants/profile_constants.dart';
import 'package:penyintas_app/features/split/domain/services/split_day_key.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

// Keluarga (4 emoji + 3 ZWJ) = 7 code point, 11 unit UTF-16, 25 byte UTF-8, SATU grapheme.
const _keluarga = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}';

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
