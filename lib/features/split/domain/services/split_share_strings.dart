/// P7 — port teks share. Domain tak boleh mengimpor `AppLocalizations`
/// (Flutter); `L10nSplitShareStrings` (presentation) mengisinya dari kunci
/// §5.1. Test memakai adapter yang sama di atas JSON asli.
abstract interface class SplitShareStrings {
  /// 'id' | 'en' — untuk `DateFormat` dan pemisah desimal persen (N5).
  String get localeTag;
  String get me;
  String get paidTag;
  String total(String amount);
  String equalHeader(String amount, int n);
  String perPerson(String amount);
  String feesIncluded(String parts);
  String discountOnly(String amount);
  String get overrideLine;
  String paidBy(String name);
  String feeTax(String percent);
  String feeService(String percent);
  String feeDiscount(String amount);
  String defaultTitle(String date);
  String get listAnd;

  /// V18 — judul share/PNG untuk split tanpa judul ("Patungan" / "Split").
  String get untitledTitle;

  /// #304 — nama teman yang kosong sesudah dibersihkan ("Teman 1").
  String unnamedFriend(int number);
}
