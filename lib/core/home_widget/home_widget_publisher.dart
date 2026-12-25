import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:home_widget/home_widget.dart';

/// Pembungkus plugin `home_widget`, yang seluruh metodenya statis.
class HomeWidgetClient {
  const HomeWidgetClient();

  static const _provider = 'PenyintasWidgetProvider';

  /// `null` menghapus kuncinya.
  Future<void> save(String key, Object? value) =>
      HomeWidget.saveWidgetData<Object>(key, value);

  Future<void> update() => HomeWidget.updateWidget(androidName: _provider);
}

/// Mengisi dan mengosongkan widget layar utama. Isinya hidup di luar database
/// dan tetap terlihat di layar HP sesudah logout.
///
/// Semua permintaan berjalan berurutan, jadi kiriman yang sedang berjalan
/// tidak bisa menimpa [clear]. Tidak pernah melempar.
class HomeWidgetPublisher {
  HomeWidgetPublisher({
    required bool Function() isSealed,
    HomeWidgetClient client = const HomeWidgetClient(),
    this.timeout = const Duration(seconds: 5),
  }) : _isSealed = isSealed,
       _client = client;

  // Harus sama dengan yang dibaca PenyintasWidgetProvider.kt.
  static const _daysToLive = 'days_to_live';
  static const _budget = 'budget_today_formatted';
  static const _status = 'budget_status';

  final bool Function() _isSealed;
  final HomeWidgetClient _client;

  /// Plugin yang menggantung tidak boleh menahan logout.
  final Duration timeout;

  Future<void> _antrean = Future.value();

  /// Isi yang terakhir berhasil terkirim, supaya yang sama tidak dikirim lagi.
  (int, String, String)? _terakhir;

  Future<void> publish({
    required int daysToLive,
    required String budget,
    required String status,
  }) => _giliran(() async {
    final isi = (daysToLive, budget, status);
    if (_isSealed() || _terakhir == isi) return;
    // Kegagalan di tengah jalan meninggalkan isi campuran.
    _terakhir = null;
    await _tulis(daysToLive, budget, status);
    _terakhir = isi;
  });

  Future<void> clear() => _giliran(() async {
    _terakhir = null;
    await _tulis(null, null, null);
  });

  Future<void> _tulis(int? daysToLive, String? budget, String? status) async {
    await Future.wait([
      _client.save(_daysToLive, daysToLive),
      _client.save(_budget, budget),
      _client.save(_status, status),
    ]);
    await _client.update();
  }

  Future<void> _giliran(Future<void> Function() kerja) =>
      _antrean = _antrean.then((_) async {
        try {
          await kerja().timeout(timeout);
        } catch (e, s) {
          try {
            FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
          } catch (_) {}
        }
      });
}
