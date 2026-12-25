import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';

/// Penanda hapus akun di memori yang mencatat penghapusannya ke [urutan].
class PenandaHapusAkunTiruan implements AccountDeletionMarker {
  PenandaHapusAkunTiruan([this.urutan]);

  final List<String>? urutan;

  @override
  AccountDeletion? current;

  @override
  bool isHeld(String uid) => current?.uid == uid;

  @override
  Future<void> load() async {}

  @override
  Future<bool> mark(String uid, DeletionStage stage) async {
    current = AccountDeletion(
      uid: uid,
      stage: stage,
      requestedAt: DateTime.utc(2026, 12, 25),
    );
    return true;
  }

  @override
  Future<void> clear() async {
    current = null;
    urutan?.add('penanda-hapus');
  }
}
