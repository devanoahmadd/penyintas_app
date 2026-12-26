import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';

/// Nilai sakelar notifikasi yang tersimpan di HP.
abstract class PushPreferenceLocalDatasource {
  /// `null` = belum pernah tersimpan di HP ini.
  Future<bool?> read();
  Future<void> write(bool enabled);

  /// Perubahan milik [uid] masih menunggu dikirim.
  Future<bool> hasPending(String uid);

  /// Salin jawaban [server], KECUALI ada perubahan pengguna yang masih antre
  /// atau [unchanged] sudah gugur. [ensureCurrent] terakhir, di dalam transaksi
  /// yang sama.
  Future<void> adopt(
    bool server, {
    required String uid,
    required bool Function() unchanged,
    required void Function() ensureCurrent,
  });
}

class PushPreferenceLocalDatasourceImpl
    implements PushPreferenceLocalDatasource {
  const PushPreferenceLocalDatasourceImpl(this._db);
  final AppDatabase _db;

  @override
  Future<bool?> read() async {
    final baris = await (_db.select(
      _db.localMeta,
    )..where((t) => t.key.equals(kLocalMetaPushEnabled))).getSingleOrNull();
    return baris == null ? null : baris.value == 'true';
  }

  @override
  Future<void> write(bool enabled) => _db
      .into(_db.localMeta)
      .insertOnConflictUpdate(
        LocalMetaCompanion.insert(
          key: kLocalMetaPushEnabled,
          value: '$enabled',
        ),
      );

  @override
  Future<bool> hasPending(String uid) async {
    final item =
        await (_db.select(_db.syncQueue)
              ..where(
                (t) => t.collectionPath.equals(
                  'users/$uid/settings/notifications',
                ),
              )
              ..limit(1))
            .getSingleOrNull();
    return item != null;
  }

  @override
  Future<void> adopt(
    bool server, {
    required String uid,
    required bool Function() unchanged,
    required void Function() ensureCurrent,
  }) => _db.transaction(() async {
    if (await hasPending(uid) || !unchanged()) return;
    await write(server);
    ensureCurrent();
  });
}
