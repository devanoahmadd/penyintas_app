import 'package:penyintas_app/features/challenge/domain/entities/challenge_status.dart';

/// T17 aturan 2 — peringkat presedensi merge.
/// Status terselesaikan SELALU menang atas `active`: minggu yang sudah tuntas
/// tidak boleh dibangkitkan kembali oleh baris `active` basi dari device lain.
int mergeRank(ChallengeStatus s) => s == ChallengeStatus.active ? 1 : 2;

/// true bila baris remote harus menimpa baris lokal.
bool remoteMenang({
  required ChallengeStatus lokalStatus,
  required DateTime lokalUpdatedAt,
  required ChallengeStatus remoteStatus,
  required DateTime remoteUpdatedAt,
}) {
  final rl = mergeRank(lokalStatus);
  final rr = mergeRank(remoteStatus);
  if (rr != rl) return rr > rl;
  return remoteUpdatedAt.isAfter(lokalUpdatedAt);
}
