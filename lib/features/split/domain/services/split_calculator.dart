import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';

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
}
