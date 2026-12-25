import 'package:penyintas_app/features/notification/domain/repositories/token_owner_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TokenOwnerStoreImpl implements TokenOwnerStore {
  TokenOwnerStoreImpl(this._prefs);

  static const _kunci = 'fcm_token_owner_uid';

  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> read() => _prefs.getString(_kunci);

  @override
  Future<void> write(String uid) => _prefs.setString(_kunci, uid);

  @override
  Future<void> clear() => _prefs.remove(_kunci);
}
