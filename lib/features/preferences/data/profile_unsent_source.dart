import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_local_datasource.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_remote_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';

/// Profil yang belum terkirim, untuk dialog logout. Profil tidak lewat
/// antrean, jadi [prepare] mengirimnya langsung.
class ProfileUnsentSource implements UnsentSource {
  const ProfileUnsentSource({
    required PreferencesLocalDatasource local,
    required PreferencesRemoteDatasource remote,
    required SessionGuard session,
  }) : _local = local,
       _remote = remote,
       _session = session;

  final PreferencesLocalDatasource _local;
  final PreferencesRemoteDatasource _remote;
  final SessionGuard _session;

  @override
  bool get sendsDirectly => true;

  /// Profil bawaan bukan isian pengguna: tidak ada yang hilang.
  Future<PreferencesEntity?> _belumTerkirim() async {
    final profil = await _local.read();
    if (profil == null || !profil.profileCompleted) return null;
    return await _local.hasPendingMirror() ? profil : null;
  }

  @override
  Future<void> prepare() async {
    final token = _session.capture();
    if (token == null) return;
    final profil = await _belumTerkirim();
    if (profil == null) return;
    await _remote.mirror(profil);
    // Bisa selesai sesudah pengguna memilih keluar; barisnya sudah milik akun
    // berikutnya.
    if (!_session.isCurrent(token)) return;
    await _local.markMirrored(DateTime.now().millisecondsSinceEpoch);
  }

  @override
  Future<bool> hasUnsent() async => await _belumTerkirim() != null;
}
