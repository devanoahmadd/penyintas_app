import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// Tiga artefak (pola `challenge_bento_l10n_test.dart`): id.json, en.json,
/// dan getter di `app_localizations.dart` (dibaca sebagai TEKS — `_t()`
/// jatuh ke nama key mentah bila getter lupa ditulis).
void main() {
  late Map<String, dynamic> id;
  late Map<String, dynamic> en;
  late String sumber;

  setUpAll(() {
    id =
        json.decode(File('assets/translations/id.json').readAsStringSync())
            as Map<String, dynamic>;
    en =
        json.decode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    sumber = File('lib/core/l10n/app_localizations.dart').readAsStringSync();
  });

  // Tabel §5.1 (golden). Kunci → (ID, EN).
  const tabel = <String, (String, String)>{
    'split_me': ('Aku', 'Me'),
    'split_share_paid_tag': ('(yang bayar)', '(paid)'),
    'split_share_total': ('Total {amount}', 'Total {amount}'),
    'split_share_equal_header': (
      'Total {amount} dibagi {n} orang',
      'Total {amount} split {n} ways',
    ),
    'split_share_per_person': ('Per orang {amount}', 'Per person {amount}'),
    'split_share_fees_included': (
      'Termasuk {parts}, dibagi sesuai pesanan.',
      'Includes {parts}, split by order.',
    ),
    'split_share_discount_only': (
      'Sudah dipotong diskon {amount}, dibagi sesuai pesanan.',
      'After a {amount} discount, split by order.',
    ),
    'split_share_override': (
      'Termasuk pajak dan biaya lain sesuai struk, dibagi sesuai pesanan.',
      'Includes tax and other charges per receipt, split by order.',
    ),
    'split_share_paid_by': (
      'Dibayar dulu oleh {name}.',
      'Paid upfront by {name}.',
    ),
    'split_share_fee_tax': ('PPN {p}%', 'tax {p}%'),
    'split_share_fee_service': ('service {p}%', 'service {p}%'),
    'split_share_fee_discount': ('diskon {amount}', 'discount {amount}'),
    'split_default_title': ('Patungan {date}', 'Split {date}'),
    'split_list_and': ('dan', 'and'),
    'split_share_untitled': ('Patungan', 'Split'),
    'split_share_friend': ('Teman {number}', 'Friend {number}'),
  };

  test('T6.1 · nilai ID & EN = tabel §5.1', () {
    for (final e in tabel.entries) {
      expect(id[e.key], e.value.$1, reason: 'id.json ${e.key}');
      expect(en[e.key], e.value.$2, reason: 'en.json ${e.key}');
    }
  });

  test('T6.2 · setiap kunci punya getter di app_localizations.dart', () {
    for (final k in tabel.keys) {
      expect(sumber.contains("'$k'"), isTrue, reason: 'getter untuk $k');
    }
  });

  test(
    'T6.3 · arah balik: semua kunci split_share_* di id.json terdaftar di tabel',
    () {
      // Kunci tombol UI Task 16, bukan bagian teks share.
      const ui = {
        'split_share_send_text',
        'split_share_send_image',
        'split_share_copy',
        'split_share_copied',
        'split_share_text_failed',
      };
      final liar = id.keys.where(
        (k) =>
            k.startsWith('split_share_') &&
            !tabel.containsKey(k) &&
            !ui.contains(k),
      );
      expect(liar, isEmpty);
    },
  );

  test(
    'T6.4 · P10: kSplitMeNameKeys == semua terjemahan split_me (huruf kecil)',
    () {
      expect(kSplitMeNameKeys, {
        (id['split_me'] as String).toLowerCase(),
        (en['split_me'] as String).toLowerCase(),
      });
    },
  );
}
