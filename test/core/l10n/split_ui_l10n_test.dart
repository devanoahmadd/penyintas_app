import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';

/// Tiga artefak (pola `challenge_bento_l10n_test.dart`) untuk 118 kunci UI
/// A3 + nilai persis untuk kunci yang disalin dari spec + konsistensi
/// placeholder ID ↔ EN.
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

  const kunci = [
    'split_list_title',
    'split_new',
    'split_empty_body',
    'split_empty_cta',
    'split_badge_recorded',
    'split_badge_unrecorded',
    'split_badge_newer',
    'split_badge_corrupt',
    'split_row_share',
    'split_month_count',
    'split_month_your_share',
    'split_month_covered',
    'split_month_unrecorded',
    'split_editor_title_new',
    'split_editor_title_edit',
    'split_mode_equal',
    'split_mode_itemized',
    'split_add_person',
    'split_me_sharing',
    'split_payer_row',
    'split_payer_sheet_title',
    'split_total_on_receipt',
    'split_add_item',
    'split_item_unassigned',
    'split_item_assign_semantics',
    'split_tax_label',
    'split_service_label',
    'split_discount_label',
    'split_override_inactive',
    'split_use_auto_total',
    'split_override_warning',
    'split_percent_hint',
    'split_title_label',
    'split_date_label',
    'split_date_moves_record',
    'split_your_share',
    'split_see_result',
    'split_discard_title',
    'split_discard_body',
    'split_discard_confirm',
    'split_limit_people',
    'split_limit_items',
    'split_invalid_more',
    'split_invalid_too_few_people',
    'split_invalid_no_sharer',
    'split_invalid_empty_items',
    'split_invalid_unassigned_item',
    'split_invalid_item_amount',
    'split_invalid_tax',
    'split_invalid_service',
    'split_invalid_discount',
    'split_invalid_subtotal',
    'split_invalid_total_empty',
    'split_invalid_total_large',
    'split_invalid_sharer_without_item',
    'split_invalid_total_below_sharers',
    'split_name_same_as_you',
    'split_name_duplicate',
    'split_name_no_text',
    'split_action_remove_friend',
    'split_action_stop_sharing',
    'split_you_covered',
    'split_you_not_sharing',
    'split_text_too_long',
    'split_session_expired',
    'split_e8_body',
    'split_e8_delete',
    'split_e8_cancel',
    'split_save_failed',
    'split_name_sheet_title',
    'split_name_hint',
    'split_name_suggestions',
    'split_add_confirm',
    'split_item_sheet_title',
    'split_item_sheet_title_edit',
    'split_item_name_hint',
    'split_item_name_example',
    'split_item_amount_label',
    'split_item_delete',
    'split_item_amount_invalid',
    'split_detail_title',
    'split_paid_by_me_note',
    'split_recorded_row',
    'split_record_my_share',
    'split_already_recorded',
    'split_recorded_done',
    'split_record_category',
    'split_record_date_note',
    'split_record_save',
    'split_menu_edit',
    'split_menu_delete',
    'split_delete_title',
    'split_delete_also_record',
    'split_deleted',
    'split_undo',
    'split_delete_failed',
    'split_unopenable_newer',
    'split_unopenable_corrupt',
    'split_not_found',
    'split_share',
    'split_share_send_text',
    'split_share_send_image',
    'split_share_copy',
    'split_share_copied',
    'split_preview_title',
    'split_preview_send',
    'split_preview_compact_note',
    'split_image_failed',
    'tx_split_chip',
    'tx_split_locked_note',
    'tx_split_origin_unopenable',
    'logout_pending_title',
    'logout_pending_body',
    'logout_pending_wait',
    'logout_pending_leave',
    // Rev 12
    'split_list_load_failed',
    'split_restore_loading',
    'split_restore_failed',
    'split_restore_retry',
    'split_load_failed',
    'split_undo_failed',
    'split_delete_permanent',
    'split_zero_share_warning',
    'logout_pending_retry',
    // Fix akhir A3 (M5)
    'split_share_text_failed',
  ];

  // Disalin dari spec (§4, §5.1, §6.4f, §9) — tak boleh berubah tanpa revisi spec.
  const dariSpec = <String, (String, String)>{
    'split_new': ("Split baru", "New split"),
    'split_empty_cta': ("Buat split pertama", "Create your first split"),
    'split_badge_recorded': ("Tercatat", "Recorded"),
    'split_badge_unrecorded': ("Belum dicatat", "Not recorded"),
    'split_badge_newer': ("Perbarui aplikasi", "Update app"),
    'split_badge_corrupt': ("Tidak bisa dibuka", "Can't be opened"),
    'split_month_count': ("{n} patungan", "Splits: {n}"),
    'split_month_your_share': ("bagianmu {amount}", "your share {amount}"),
    'split_month_covered': ("kamu talangi {amount}", "you covered {amount}"),
    'split_month_unrecorded': (
      "{amount} belum dicatat",
      "{amount} not recorded",
    ),
    'split_editor_title_new': ("Split Baru", "New Split"),
    'split_mode_equal': ("Rata", "Equal"),
    'split_mode_itemized': ("Per item", "By item"),
    'split_add_person': ("Tambah nama", "Add name"),
    'split_me_sharing': ("Aku ikut menanggung", "I'm sharing this"),
    'split_payer_row': ("Yang bayar: {name}", "Paid by: {name}"),
    'split_total_on_receipt': ("Total di struk", "Receipt total"),
    'split_add_item': ("Tambah item", "Add item"),
    'split_item_assign_semantics': (
      "{item}, ditanggung {names}",
      "{item}, shared by {names}",
    ),
    'split_override_inactive': (
      "Tidak dipakai — total mengikuti struk",
      "Not used — total follows the receipt",
    ),
    'split_use_auto_total': ("Pakai hitungan otomatis", "Use automatic total"),
    'split_percent_hint': (
      "Di luar 0–40%? Isi Total di struk langsung.",
      "Outside 0–40%? Enter the receipt total directly.",
    ),
    'split_date_moves_record': (
      "Catatan pengeluaranmu ikut pindah ke tanggal ini.",
      "Your expense record moves to this date too.",
    ),
    'split_your_share': ("Bagianmu", "Your share"),
    'split_see_result': ("Lihat hasil", "See result"),
    'split_discard_title': ("Buang split ini?", "Discard this split?"),
    'split_invalid_more': ("+{n} lagi", "+{n} more"),
    'split_invalid_unassigned_item': (
      "Ada item belum ditanggung",
      "An item isn't assigned yet",
    ),
    'split_invalid_sharer_without_item': (
      "{name} belum ikut item apa pun.",
      "{name} isn't on any item yet.",
    ),
    'split_invalid_total_below_sharers': (
      "Total terlalu kecil untuk dibagi {n} orang.",
      "Total is too small to split {n} ways.",
    ),
    'split_name_same_as_you': (
      "Nama ini sama dengan namamu. Bedakan, mis. '{name} K'.",
      "This matches your name. Tell them apart, e.g. '{name} K'.",
    ),
    'split_name_no_text': (
      "Nama ini hanya berisi tanda format. Tambahkan huruf.",
      "This name is only formatting symbols. Add some letters.",
    ),
    'split_name_duplicate': (
      "Nama ini sudah ada. Bedakan, mis. '{name} K'.",
      "This name is already here. Tell them apart, e.g. '{name} K'.",
    ),
    'split_action_remove_friend': ("Hapus {name}", "Remove {name}"),
    'split_action_stop_sharing': (
      "Matikan Aku ikut menanggung",
      "Stop sharing this myself",
    ),
    'split_you_covered': ("Kamu menalangi {amount}", "You covered {amount}"),
    'split_you_not_sharing': (
      "Kamu tidak ikut menanggung",
      "You're not sharing this one",
    ),
    'split_text_too_long': (
      "Terlalu panjang. Coba lebih singkat.",
      "Too long. Try something shorter.",
    ),
    'split_session_expired': (
      "Sesi berakhir. Masuk lagi untuk menyimpan.",
      "Your session ended. Sign in again to save.",
    ),
    'split_e8_body': (
      "Bagianmu jadi {zero}. Hapus catatan pengeluaran {amount}?",
      "Your share becomes {zero}. Delete the {amount} expense record?",
    ),
    'split_e8_delete': ("Hapus", "Delete"),
    'split_e8_cancel': ("Batal simpan", "Don't save"),
    'split_name_sheet_title': ("Tambah nama", "Add name"),
    'split_item_sheet_title': ("Tambah item", "Add item"),
    'split_paid_by_me_note': (
      "Talanganmu {amount} tidak dicatat sebagai pengeluaran. Saat teman bayar balik, tidak perlu dicatat sebagai pemasukan.",
      "Your {amount} advance isn't recorded as spending. When friends pay you back, you don't need to record it as income.",
    ),
    'split_recorded_row': (
      "Tercatat sebagai pengeluaran · {category}",
      "Recorded as spending · {category}",
    ),
    'split_record_my_share': ("Catat bagianku", "Record my share"),
    'split_already_recorded': ("Sudah tercatat", "Already recorded"),
    'split_record_date_note': (
      "Ikut tanggal split. Ganti lewat menu Ubah.",
      "Follows the split date. Change it from the Edit menu.",
    ),
    'split_deleted': ("Split dihapus", "Split deleted"),
    'split_undo': ("Urungkan", "Undo"),
    'split_unopenable_newer': (
      "Perbarui aplikasi untuk membuka split ini.",
      "Update the app to open this split.",
    ),
    'split_unopenable_corrupt': (
      "Split ini tidak bisa dibuka.",
      "This split can't be opened.",
    ),
    'split_not_found': (
      "Split ini sudah dihapus.",
      "This split has been deleted.",
    ),
    'split_share': ("Bagikan", "Share"),
    'split_share_send_text': ("Kirim teks", "Send text"),
    'split_share_send_image': ("Kirim gambar", "Send image"),
    'split_share_copy': ("Salin teks", "Copy text"),
    'split_preview_send': ("Kirim", "Send"),
    'split_preview_compact_note': (
      "Rincian menu lengkap ada di teks.",
      "Full item details are in the text.",
    ),
    'split_image_failed': (
      "Gambar belum bisa dibuat. Coba kirim teks.",
      "The image couldn't be made. Try sending text.",
    ),
    'split_share_text_failed': (
      "Teks belum terkirim. Coba salin teks.",
      "The text wasn't sent. Try copying it.",
    ),
    'tx_split_chip': ("PATUNGAN", "SPLIT"),
    'tx_split_locked_note': (
      "Nominal & tanggal mengikuti split {title}",
      "Amount & date follow the split {title}",
    ),
    'tx_split_origin_unopenable': (
      "Split asal tidak bisa dibuka",
      "The original split can't be opened",
    ),
    'logout_pending_title': ("Perubahan belum tersimpan", "Unsaved changes"),
    'logout_pending_body': (
      "Ada perubahan yang belum tersimpan ke cloud. Kalau keluar sekarang, perubahan itu hilang.",
      "Some changes haven't reached the cloud yet. If you log out now, they'll be lost.",
    ),
    'logout_pending_wait': ("Tunggu dulu", "Wait"),
    'logout_pending_leave': ("Keluar saja", "Log out anyway"),
    // Rev 12 (V2, V12, V13, V14, V18, V19)
    'split_invalid_discount': (
      "Diskon harus lebih kecil dari subtotal + service.",
      "Discount must be less than subtotal + service.",
    ),
    'split_restore_loading': (
      "Memuat riwayat dari cloud…",
      "Loading your history from the cloud…",
    ),
    'split_restore_failed': (
      "Riwayat dari cloud belum bisa dimuat. Cek koneksimu, lalu coba lagi.",
      "We couldn't load your cloud history. Check your connection, then try again.",
    ),
    'split_restore_retry': ("Coba lagi", "Try again"),
    'split_list_load_failed': (
      "Riwayat belum bisa dimuat. Coba buka lagi, ya.",
      "History couldn't load. Please try opening it again.",
    ),
    'split_load_failed': (
      "Split ini gagal dibuka. Coba buka lagi, ya.",
      "This split couldn't load. Please try opening it again.",
    ),
    'split_undo_failed': (
      "Split belum bisa dipulihkan.",
      "The split couldn't be restored.",
    ),
    'split_delete_permanent': (
      "Split ini tidak bisa diurungkan setelah dihapus.",
      "This split can't be restored once deleted.",
    ),
    'split_zero_share_warning': (
      "Ada yang bagiannya {amount}. Cek lagi pembagian itemnya, ya.",
      "Someone's share is {amount}. Please check the items again.",
    ),
    'logout_pending_retry': ("Coba kirim lagi", "Try sending again"),
    // V25 (review l10n 2026-10-13) — judul layar Huruf Kapital & pesan batas ber-placeholder.
    'split_editor_title_edit': ("Ubah Split", "Edit Split"),
    'split_detail_title': ("Detail Split", "Split Details"),
    'split_limit_people': ("Maksimal {n} orang.", "Up to {n} people."),
    'split_limit_items': ("Maksimal {n} item.", "Up to {n} items."),
    'split_invalid_item_amount': (
      "Nominal tiap item antara {min} dan {max}.",
      "Each item must be between {min} and {max}.",
    ),
    'split_invalid_subtotal': (
      "Subtotal maksimal {amount}.",
      "Subtotal can be at most {amount}.",
    ),
    'split_invalid_total_large': (
      "Total maksimal {amount}.",
      "The total can be at most {amount}.",
    ),
    'split_item_amount_invalid': (
      "Nominal {min} sampai {max}.",
      "Amount must be {min} to {max}.",
    ),
  };

  test('T16.1 · semua kunci ada di id.json DAN en.json', () {
    for (final k in kunci) {
      expect(id.containsKey(k), isTrue, reason: 'id.json kekurangan $k');
      expect(en.containsKey(k), isTrue, reason: 'en.json kekurangan $k');
    }
  });

  test('T16.2 · setiap kunci punya getter di app_localizations.dart', () {
    for (final k in kunci) {
      expect(sumber.contains("'$k'"), isTrue, reason: 'getter untuk $k');
    }
  });

  test('T16.3 · nilai kunci asal spec persis', () {
    for (final e in dariSpec.entries) {
      expect(id[e.key], e.value.$1, reason: 'id ${e.key}');
      expect(en[e.key], e.value.$2, reason: 'en ${e.key}');
    }
  });

  test('T16.4 · placeholder ID == EN untuk setiap kunci', () {
    final pola = RegExp(r'\{(\w+)\}');
    for (final k in kunci) {
      final a = pola.allMatches(id[k] as String).map((m) => m.group(1)).toSet();
      final b = pola.allMatches(en[k] as String).map((m) => m.group(1)).toSet();
      expect(a, b, reason: k);
    }
  });

  test(
    'T16.6 · V17: getter memakai substitusi SATU-LINTASAN — teks pengguna tak dipindai ulang',
    () {
      final l = AppLocalizations(
        const Locale('id'),
        id.map((k, v) => MapEntry(k, v.toString())),
      );
      expect(
        l.splitItemAssignSemantics('{names}', 'Raka'),
        '{names}, ditanggung Raka',
      );
      expect(
        l.splitNameDuplicate('{name}'),
        "Nama ini sudah ada. Bedakan, mis. '{name} K'.",
      );
    },
  );

  test(
    'T16.7 · V25: tak ada angka batas ditulis di JSON — pesan batas memakai placeholder',
    () {
      for (final k in [
        'split_limit_people',
        'split_limit_items',
        'split_invalid_item_amount',
        'split_invalid_subtotal',
        'split_invalid_total_large',
        'split_item_amount_invalid',
      ]) {
        for (final v in [id[k] as String, en[k] as String]) {
          expect(v, contains('{'), reason: k);
          expect(
            RegExp(r'\d').hasMatch(v),
            isFalse,
            reason: '$k: "$v" memuat angka tertulis',
          );
        }
      }
    },
  );

  test(
    'T16.5 · arah balik: kunci split_* / tx_split_* / logout_pending_* di id.json terdaftar',
    () {
      const share = {
        'split_me',
        'split_share_paid_tag',
        'split_share_total',
        'split_share_equal_header',
        'split_share_per_person',
        'split_share_fees_included',
        'split_share_discount_only',
        'split_share_override',
        'split_share_paid_by',
        'split_share_fee_tax',
        'split_share_fee_service',
        'split_share_fee_discount',
        'split_default_title',
        'split_list_and',
        'split_share_untitled',
        'split_share_friend',
      };
      final liar = id.keys.where(
        (k) =>
            (k.startsWith('split_') ||
                k.startsWith('tx_split_') ||
                k.startsWith('logout_pending_')) &&
            !kunci.contains(k) &&
            !share.contains(k),
      );
      expect(liar, isEmpty);
    },
  );
}
