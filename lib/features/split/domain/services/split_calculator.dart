import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_name_issue.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_result.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// Mesin hitung A3 (spec §3). MURNI: tanpa Flutter, tanpa I/O, tanpa double.
///
/// HANYA untuk int 64-bit native — tidak ada target web (int web 2⁵³).
/// Perkalian terbesar: subtotalOrang (≤ 10⁹) × grandTotal (≤ 10⁹) = 10¹⁸
/// < 9,22 × 10¹⁸.
abstract final class SplitCalculator {
  /// Naik HANYA saat aturan hitung berubah. Disimpan sbg `result.cv` (S-B6).
  static const calculatorVersion = 1;

  /// Half-up integer tunggal untuk x ≥ 0: `(x × bp + 5000) ~/ 10000`.
  static int bulat(int x, int bp) => (x * bp + 5000) ~/ 10000;

  static int serviceOf(int subtotal, int serviceBp) =>
      bulat(subtotal, serviceBp);

  /// R1 — PPN atas (subtotal + service − diskon), praktik PB1 restoran.
  /// Dasar ≤ 0 (diskon kebesaran) dikembalikan apa adanya — penolakannya
  /// urusan `compute` (`discountTooLarge`/`totalNotPositive`), bukan di sini.
  static int hitungBantu({
    required int subtotal,
    required int taxBp,
    required int serviceBp,
    required int discount,
  }) {
    final dasar = subtotal + serviceOf(subtotal, serviceBp) - discount;
    if (dasar <= 0) return dasar;
    return dasar + bulat(dasar, taxBp);
  }

  /// R2 — subtotal per orang. Item dibagi rata ke penerimanya; sisa
  /// `amount % k` → pembayar bila ia penerima item itu, selain itu →
  /// penerima pertama MENURUT URUTAN PESERTA (bukan urutan `assignees`).
  /// Σ hasil == Σ amount item yang punya penerima, eksak.
  ///
  /// V6 — [participants] yang diberikan `compute` = PENANGGUNG saja, sehingga
  /// penerima = `assignees ∩ penanggung`: id non-penanggung, id asing, dan
  /// duplikat di `assignees` tak pernah menerima bagian.
  static Map<String, int> personSubtotals({
    required List<SplitParticipant> participants,
    required List<SplitItem> items,
    required String payerId,
  }) {
    final urutan = [for (final p in participants) p.id];
    final hasil = {for (final id in urutan) id: 0};
    for (final item in items) {
      final penerima = [
        for (final id in urutan)
          if (item.assignees.contains(id)) id,
      ];
      if (penerima.isEmpty) continue;
      final dasar = item.amount ~/ penerima.length;
      final sisa = item.amount % penerima.length;
      for (final id in penerima) {
        hasil[id] = hasil[id]! + dasar;
      }
      final penerimaSisa = penerima.contains(payerId)
          ? payerId
          : penerima.first;
      hasil[penerimaSisa] = hasil[penerimaSisa]! + sisa;
    }
    return hasil;
  }

  /// R3 — sisa rupiah setelah semua bagian dasar dilantai, SELURUHNYA ke:
  /// (1) pembayar, bila ia penanggung dan bagian dasarnya > 0; selain itu
  /// (2) penanggung berbagian dasar terbesar; seri → yang lebih dulu di
  /// [sharerOrder]. Invarian: Σ hasil == [grandTotal].
  static Map<String, int> allocateRemainder({
    required Map<String, int> bases,
    required List<String> sharerOrder,
    required String payerId,
    required int grandTotal,
  }) {
    final hasil = Map<String, int>.of(bases);
    final sisa = grandTotal - hasil.values.fold<int>(0, (a, b) => a + b);
    assert(sisa >= 0 && sisa < sharerOrder.length, 'sisa R3 di luar rentang');
    if (sisa == 0) return hasil;
    final dasarPembayar = hasil[payerId];
    var tujuan = sharerOrder.first;
    if (dasarPembayar != null && dasarPembayar > 0) {
      tujuan = payerId;
    } else {
      for (final id in sharerOrder) {
        // `>` ketat: seri → yang lebih dulu di urutan.
        if (hasil[id]! > hasil[tujuan]!) tujuan = id;
      }
    }
    hasil[tujuan] = hasil[tujuan]! + sisa;
    return hasil;
  }

  /// R4 — Rata: `grandTotal ÷ jumlah penanggung` + R3.
  static Map<String, int> equalShares({
    required int grandTotal,
    required List<String> sharerOrder,
    required String payerId,
  }) {
    final dasar = grandTotal ~/ sharerOrder.length;
    return allocateRemainder(
      bases: {for (final id in sharerOrder) id: dasar},
      sharerOrder: sharerOrder,
      payerId: payerId,
      grandTotal: grandTotal,
    );
  }

  /// R2 lanjutan — bagian dasar = `subtotalOrang × grandTotal ~/ subtotal`
  /// (lantai), lalu R3. Hanya penanggung di [sharerOrder] yang mendapat kunci.
  static Map<String, int> itemizedShares({
    required Map<String, int> personSubtotals,
    required List<String> sharerOrder,
    required int subtotal,
    required int grandTotal,
    required String payerId,
  }) {
    return allocateRemainder(
      bases: {
        for (final id in sharerOrder)
          id: personSubtotals[id]! * grandTotal ~/ subtotal,
      },
      sharerOrder: sharerOrder,
      payerId: payerId,
      grandTotal: grandTotal,
    );
  }

  /// Kunci nama "dirimu" untuk cek `duplicateName` (N6, C5, P10): semua
  /// terjemahan `splitMe` + `meName` ternormalisasi bila tak kosong.
  static Set<String> selfNameKeysFor(String? meName) {
    final k = meName == null ? '' : nameKey(meName);
    return {...kSplitMeNameKeys, if (k.isNotEmpty) k};
  }

  static bool _bpSah(int bp) => bp >= 0 && bp <= kSplitBpMax;

  /// PPN dan service sama-sama dalam 0..[kSplitBpMax] → hitungan otomatis
  /// boleh menggantikan override yang nilainya sama.
  static bool helperBpValid(SplitDraft d) =>
      _bpSah(d.taxBp) && _bpSah(d.serviceBp);

  /// S-B3 + S-B4 + P13. Dipanggil writer SEBELUM menghitung snapshot.
  static SplitDraft normalize(SplitDraft d) {
    if (d.mode == SplitMode.equal) {
      return d.copyWith(
        items: const [],
        taxBp: 0,
        serviceBp: 0,
        discount: 0,
        totalOverride: null,
      );
    }
    final subtotal = d.items.fold(0, (a, it) => a + it.amount);
    final bantu = hitungBantu(
      subtotal: subtotal,
      taxBp: d.taxBp,
      serviceBp: d.serviceBp,
      discount: d.discount,
    );
    // Override yang == hitungan berlebih HANYA bila hitungan itu sendiri sah;
    // dengan bp di luar rentang, override satu-satunya sumber total.
    final override = d.totalOverride == bantu && helperBpValid(d)
        ? null
        : d.totalOverride;
    final penanggung = {
      for (final p in d.participants)
        if (p.sharing) p.id,
    };
    return d.copyWith(
      equalTotal: null,
      // V6 — assignees ∩ penanggung, tanpa duplikat, urutan asli (toSet =
      // LinkedHashSet). Payload tersimpan selalu bersih; codec tetap menolak
      // yang kotor (data cloud bisa dimanipulasi).
      items: [
        for (final it in d.items)
          it.copyWith(
            assignees: [
              for (final a in it.assignees.toSet())
                if (penanggung.contains(a)) a,
            ],
          ),
      ],
      totalOverride: override,
      // P13 — rules mewajibkan 0..4000 SELALU; helper yang diabaikan karena
      // override aktif tak boleh membuat dokumen ditolak rules selamanya.
      // Tanpa override bp dibiarkan, supaya `compute` tetap menolaknya
      // (E21). Invarian (T4.43): `compute(d)` dan `compute(normalize(d))`
      // selalu sepakat soal sah, total, dan bagianku — editor menilai yang
      // pertama, writer yang kedua.
      taxBp: override != null && !_bpSah(d.taxBp) ? 0 : d.taxBp,
      serviceBp: override != null && !_bpSah(d.serviceBp) ? 0 : d.serviceBp,
    );
  }

  /// R1–R6. Draft tak sah → `shares` kosong, `myShare` 0 (P12).
  static SplitResult compute(
    SplitDraft d, {
    Set<String> selfNameKeys = const {},
  }) {
    final alasan = <SplitInvalidReason>{};
    final orang = d.participants;
    final penanggung = [
      for (final p in orang)
        if (p.sharing) p.id,
    ];

    if (orang.length < kSplitMinPeople) {
      alasan.add(SplitInvalidReason.tooFewPeople);
    }
    if (penanggung.isEmpty) alasan.add(SplitInvalidReason.noSharer);
    final masalahNama = _nameIssues(orang, selfNameKeys);
    if (masalahNama.isNotEmpty) alasan.add(SplitInvalidReason.duplicateName);

    final perItem = d.mode == SplitMode.itemized;
    final penanggungSet = penanggung.toSet();
    var subtotal = 0;
    int? bantu;
    final belumDitugaskan = <String>{};
    var tanpaItem = const <String>[];
    if (perItem) {
      if (d.items.isEmpty) alasan.add(SplitInvalidReason.emptyItems);
      for (final it in d.items) {
        // V6 — ditugaskan = ada PENANGGUNG di assignees (bukan sekadar peserta).
        if (!it.assignees.any(penanggungSet.contains)) {
          belumDitugaskan.add(it.id);
        }
      }
      if (belumDitugaskan.isNotEmpty) {
        alasan.add(SplitInvalidReason.unassignedItem);
      }
      if (d.items.isNotEmpty) {
        // P11 — hanya bila ada item.
        tanpaItem = [
          for (final id in penanggung)
            if (!d.items.any((it) => it.assignees.contains(id))) id,
        ];
        if (tanpaItem.isNotEmpty) {
          alasan.add(SplitInvalidReason.sharerWithoutItem);
        }
      }
      if (d.items.any(
        (it) =>
            it.amount < kSplitItemAmountMin || it.amount > kSplitItemAmountMax,
      )) {
        alasan.add(SplitInvalidReason.itemAmountOutOfRange);
      }
      subtotal = d.items.fold(0, (a, it) => a + it.amount);
      bantu = hitungBantu(
        subtotal: subtotal,
        taxBp: d.taxBp,
        serviceBp: d.serviceBp,
        discount: d.discount,
      );
      if (d.totalOverride == null) {
        // S-B4 — helper hanya dinilai bila override TIDAK aktif.
        if (d.taxBp < 0 || d.taxBp > kSplitBpMax) {
          alasan.add(SplitInvalidReason.taxOutOfRange);
        }
        if (d.serviceBp < 0 || d.serviceBp > kSplitBpMax) {
          alasan.add(SplitInvalidReason.serviceOutOfRange);
        }
        if (d.discount < 0 ||
            (d.discount > 0 &&
                d.discount >= subtotal + serviceOf(subtotal, d.serviceBp))) {
          alasan.add(SplitInvalidReason.discountTooLarge);
        }
      }
      if (subtotal > kSplitSubtotalMax) {
        alasan.add(SplitInvalidReason.subtotalTooLarge);
      }
    }

    final grand = perItem ? (d.totalOverride ?? bantu!) : (d.equalTotal ?? 0);
    if (grand < 1) {
      alasan.add(SplitInvalidReason.totalNotPositive);
    } else if (grand < penanggung.length) {
      alasan.add(SplitInvalidReason.totalBelowSharers);
    }
    if (grand > kSplitGrandTotalMax) {
      alasan.add(SplitInvalidReason.totalTooLarge);
    }

    final terurut = alasan.toList()..sort((a, b) => a.index.compareTo(b.index));
    if (terurut.isNotEmpty) {
      return SplitResult(
        grandTotal: grand < 0 ? 0 : grand,
        shares: const {},
        myShare: 0,
        unassignedItemIds: belumDitugaskan,
        invalidReasons: terurut,
        helperTotal: bantu,
        subtotal: subtotal,
        nameIssues: masalahNama,
        sharersWithoutItem: tanpaItem,
      );
    }

    final shares = perItem
        ? itemizedShares(
            // V6 — hanya penanggung yang bisa menerima bagian item.
            personSubtotals: personSubtotals(
              participants: [
                for (final p in orang)
                  if (p.sharing) p,
              ],
              items: d.items,
              payerId: d.payerId,
            ),
            sharerOrder: penanggung,
            subtotal: subtotal,
            grandTotal: grand,
            payerId: d.payerId,
          )
        : equalShares(
            grandTotal: grand,
            sharerOrder: penanggung,
            payerId: d.payerId,
          );
    return SplitResult(
      grandTotal: grand,
      shares: shares,
      myShare: shares[d.me.id] ?? 0,
      unassignedItemIds: belumDitugaskan,
      invalidReasons: const [],
      helperTotal: bantu,
      subtotal: subtotal,
      nameIssues: masalahNama,
      sharersWithoutItem: tanpaItem,
    );
  }

  static List<SplitNameIssue> _nameIssues(
    List<SplitParticipant> orang,
    Set<String> selfNameKeys,
  ) {
    final terlihat = <String>{};
    final hasil = <SplitNameIssue>[];
    for (final p in orang) {
      if (p.isMe) continue;
      final k = nameKey(p.name);
      if (k.isEmpty) continue; // nama kosong dicegah sheet & ditolak codec
      if (selfNameKeys.contains(k)) {
        hasil.add(SplitNameIssue(p.id, SplitNameIssueKind.sameAsYou));
      } else if (!terlihat.add(k)) {
        hasil.add(SplitNameIssue(p.id, SplitNameIssueKind.duplicate));
      }
    }
    return hasil;
  }
}
