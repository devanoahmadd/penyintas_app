import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/notification/data/datasources/token_owner_store_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

base class _PenyimpananRusak extends InMemorySharedPreferencesAsync {
  _PenyimpananRusak() : super.empty();

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) =>
      Future.error(StateError('rusak'));

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => Future.error(StateError('rusak'));

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) => Future.error(StateError('rusak'));
}

void main() {
  TokenOwnerStoreImpl buat() => TokenOwnerStoreImpl(SharedPreferencesAsync());

  test(
    'write → read mengembalikan uid, juga dari objek baru; clear → null',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final store = buat();
      expect(await store.read(), isNull);

      await store.write('a');
      expect(await store.read(), 'a');
      expect(await buat().read(), 'a');

      await store.clear();
      expect(await buat().read(), isNull);
    },
  );

  // Pemanggil yang memilih arah aman, jadi galatnya tidak boleh ditelan.
  test('penyimpanan melempar → read, write, dan clear melempar', () async {
    SharedPreferencesAsyncPlatform.instance = _PenyimpananRusak();
    final store = buat();
    await expectLater(store.read(), throwsStateError);
    await expectLater(store.write('a'), throwsStateError);
    await expectLater(store.clear(), throwsStateError);
  });
}
