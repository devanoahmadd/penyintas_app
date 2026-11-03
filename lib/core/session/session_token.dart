import 'package:equatable/equatable.dart';

/// K4 (§6.4d) — identitas sesi yang ditangkap SEKALI di awal unit kerja.
/// Murni (tanpa Drift/Firebase) supaya entitas domain boleh memegangnya
/// (snapshot undo hapus, Task 11).
class SessionToken extends Equatable {
  const SessionToken(this.uid, this.epoch);
  final String uid;
  final int epoch;

  @override
  List<Object?> get props => [uid, epoch];
}
