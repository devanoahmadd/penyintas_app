/// Alasan draft belum sah (R6). URUTAN DEKLARASI = URUTAN PRIORITAS —
/// `SplitCalculator.compute` mengurutkan hasil berdasarkan `index`. Jangan
/// mengurutkan ulang deklarasi ini (dikunci T2.13).
enum SplitInvalidReason {
  tooFewPeople,
  noSharer,
  duplicateName,
  emptyItems,
  unassignedItem,
  sharerWithoutItem,
  itemAmountOutOfRange,
  taxOutOfRange,
  serviceOutOfRange,
  discountTooLarge,
  subtotalTooLarge,
  totalNotPositive,
  totalBelowSharers,
  totalTooLarge,
}
