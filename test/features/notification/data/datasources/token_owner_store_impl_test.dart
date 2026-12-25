import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/notification/data/datasources/token_owner_store_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../helpers/prefs_tiruan.dart';

void main() {
  late PrefsTiruan prefs;
  TokenOwnerStoreImpl buat() => TokenOwnerStoreImpl(SharedPreferencesAsync());

  setUp(() {
    prefs = PrefsTiruan();
    SharedPreferencesAsyncPlatform.instance = prefs;
  });

  test(
    'write → read mengembalikan uid, juga dari objek baru; clear → null',
    () async {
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
    prefs
      ..gagalBaca = true
      ..gagalTulis = 99;
    final store = buat();
    await expectLater(store.read(), throwsStateError);
    await expectLater(store.write('a'), throwsStateError);
    await expectLater(store.clear(), throwsStateError);
  });
}
