/// Path yang kirimannya sudah sampai di server, berurutan. Hanya di memori.
///
/// Dipakai [PullGuard]: jawaban server yang diminta sebelum sebuah kiriman
/// sampai bisa sudah basi untuk dokumen itu. Pembandingnya nomor urut, bukan
/// jam, dan bukan "pernah terkirim di sesi ini" — perubahan dari HP lain yang
/// datang sesudahnya tidak boleh ikut dilewati.
class SentPaths {
  SentPaths({required int Function() sessionEpoch})
    : _sessionEpoch = sessionEpoch,
      _epoch = sessionEpoch();

  final int Function() _sessionEpoch;
  int _epoch;

  /// Nomor urut terakhir tiap path. Penghitungnya tidak diulang saat sesi
  /// berganti, supaya mark lama tetap lebih kecil dari catatan sesi baru.
  final _terakhir = <String, int>{};
  int _nomor = 0;

  int get mark => _nomor;

  void record(String path) {
    _buangSesiLama();
    _terakhir[path] = ++_nomor;
  }

  /// Path yang tercatat sesudah [mark].
  Set<String> since(int mark) {
    _buangSesiLama();
    return {
      for (final e in _terakhir.entries)
        if (e.value > mark) e.key,
    };
  }

  void _buangSesiLama() {
    final kini = _sessionEpoch();
    if (kini == _epoch) return;
    _epoch = kini;
    _terakhir.clear();
  }
}
