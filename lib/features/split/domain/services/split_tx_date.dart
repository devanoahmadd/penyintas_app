import 'package:penyintas_app/core/utils/date_helper.dart';

/// P4 — tanggal transaksi tertaut. Hari = [dayKey]; jam:menit = [wallTime]
/// (meniru backdate AddTransaction: jam dari jam dinding, detik dibuang).
/// Dijepit ke [now] HANYA bila harinya = hari ini dan hasilnya melampaui
/// [now] — tak pernah menggeser HARI, jadi split & transaksinya selalu
/// ber-dayKey sama (C3), juga saat dayKey di depan hari ini device.
DateTime splitTxDate({
  required int dayKey,
  required DateTime wallTime,
  required DateTime now,
}) {
  final d = localMidnightOf(dayKey);
  final kandidat = DateTime(
    d.year,
    d.month,
    d.day,
    wallTime.hour,
    wallTime.minute,
  );
  if (localDayKey(now) == dayKey && kandidat.isAfter(now)) {
    return DateTime(d.year, d.month, d.day, now.hour, now.minute);
  }
  return kandidat;
}
