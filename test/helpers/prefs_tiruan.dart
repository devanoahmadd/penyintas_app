import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Penyimpanan `SharedPreferencesAsync` di memori yang bisa dibuat gagal.
base class PrefsTiruan extends InMemorySharedPreferencesAsync {
  PrefsTiruan() : super.empty();

  /// Berapa penulisan (termasuk penghapusan) berikutnya yang gagal.
  int gagalTulis = 0;
  bool gagalBaca = false;

  void _tulis() {
    if (gagalTulis > 0) {
      gagalTulis--;
      throw StateError('penyimpanan gagal');
    }
  }

  @override
  Future<String?> getString(
    String key,
    SharedPreferencesOptions options,
  ) async {
    if (gagalBaca) throw StateError('penyimpanan gagal');
    return super.getString(key, options);
  }

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    _tulis();
    return super.setString(key, value, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    _tulis();
    return super.clear(parameters, options);
  }
}
