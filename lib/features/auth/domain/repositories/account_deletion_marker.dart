import 'package:equatable/equatable.dart';

/// `requested`: server diminta menghapus, jawabannya belum pasti.
/// `confirmed`: akunnya pasti sudah tidak ada.
enum DeletionStage { requested, confirmed }

class AccountDeletion extends Equatable {
  const AccountDeletion({
    required this.uid,
    required this.stage,
    required this.requestedAt,
  });

  final String uid;
  final DeletionStage stage;
  final DateTime requestedAt;

  @override
  List<Object?> get props => [uid, stage, requestedAt];
}

/// Jejak permintaan hapus akun, di luar Drift supaya selamat dari sapuan.
/// Tidak pernah melempar. Salinan di memori diisi lebih dulu.
abstract class AccountDeletionMarker {
  AccountDeletion? get current;

  /// Selama penanda milik [uid] ada, token dan antreannya tidak dikirim.
  bool isHeld(String uid);

  Future<void> load();

  /// `false` = tidak tersimpan walau dicoba dua kali. Untuk
  /// [DeletionStage.requested], isinya kembali seperti sebelum dipanggil.
  Future<bool> mark(String uid, DeletionStage stage);

  Future<void> clear();
}
