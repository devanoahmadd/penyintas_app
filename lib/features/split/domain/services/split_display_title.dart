import 'package:intl/intl.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_strings.dart';

/// S-D3 — judul kosong disimpan "" dan DIRENDER di sini: ID "Patungan 24 Sep",
/// EN "Split Sep 24" (tanggal = tanggal split). Ganti bahasa → ikut berganti.
String splitDisplayTitle({
  required String title,
  required int dayKey,
  required SplitShareStrings s,
}) {
  final t = title.trim();
  if (t.isNotEmpty) return t;
  return s.defaultTitle(
    DateFormat.MMMd(s.localeTag).format(localMidnightOf(dayKey)),
  );
}
