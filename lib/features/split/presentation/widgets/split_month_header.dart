import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';

/// Tinggi minimum header bulan (dp) — pada skala teks 1,0 dengan segmen penuh.
const double _tinggiMinHeader = 76;

/// Pemisah antarsegmen ringkasan (sama dengan bentuk literal di berkas split lain).
const String _pemisahSegmen = ' · ';

/// Spasi tak-putus: "Rp" dan angkanya tak boleh terpisah baris.
String _rupiahUtuh(int n) => formatRupiah(n).replaceAll(' ', '\u00A0');

double _tinggiTeks(TextScaler skala, TextStyle gaya) =>
    skala.scale(gaya.fontSize ?? 12) * (gaya.height ?? 1.3);

/// Tinggi header = baris bulan + jarak + 2 baris segmen (bodySmall) menurut
/// skala teks pengguna + 2×`sm`, minimal 76. Mengikuti skala supaya skala 2,0
/// tak memotong baris segmen.
double splitMonthHeaderExtent(BuildContext context) {
  final skala = MediaQuery.textScalerOf(context);
  final butuh =
      _tinggiTeks(skala, AppTextStyles.caption) +
      AppSpacing.xs +
      2 * _tinggiTeks(skala, AppTextStyles.bodySmall) +
      2 * AppSpacing.sm;
  return butuh > _tinggiMinHeader ? butuh : _tinggiMinHeader;
}

/// Header section bulan: caption `textSoft*` di latar `bg*` solid (agar baris
/// yang digulir di bawahnya tak tembus pandang saat header menempel).
class SplitMonthHeader extends StatelessWidget {
  const SplitMonthHeader({super.key, required this.group, this.summary});
  final SplitMonthGroup group;

  /// Null = stream ringkasan belum emit → hanya nama bulan.
  final SplitMonthlySummary? summary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bulan = DateTime(group.monthKey ~/ 100, group.monthKey % 100);
    final teks = DateFormat(
      'MMMM y',
      context.l10n.locale.languageCode,
    ).format(bulan).toUpperCase();
    final l10n = context.l10n;
    final warna = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final segmen = [
      if (summary case final s?) ...[
        l10n.splitMonthCount(s.count),
        if (s.myShareSum > 0)
          l10n.splitMonthYourShare(_rupiahUtuh(s.myShareSum)),
        if (s.coveredSum > 0) l10n.splitMonthCovered(_rupiahUtuh(s.coveredSum)),
        if (s.unrecordedSum > 0)
          l10n.splitMonthUnrecorded(_rupiahUtuh(s.unrecordedSum)),
      ],
    ];
    return Container(
      color: isDark ? AppColors.bgDark : AppColors.bgLight,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              teks,
              // Satu baris: tinggi delegate dihitung untuk satu baris teks.
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: warna),
            ),
          ),
          // Segmen kosong → baris 2 tak digambar.
          if (segmen.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              segmen.join(_pemisahSegmen),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(color: warna),
            ),
          ],
        ],
      ),
    );
  }
}

/// Delegate header menempel (`pinned`). Tinggi tetap per-build (`extent`),
/// dihitung pemanggil dari skala teks.
class SplitMonthHeaderDelegate extends SliverPersistentHeaderDelegate {
  const SplitMonthHeaderDelegate({
    required this.group,
    required this.extent,
    this.summary,
  });
  final SplitMonthGroup group;
  final SplitMonthlySummary? summary;
  final double extent;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SplitMonthHeader(group: group, summary: summary);

  @override
  bool shouldRebuild(covariant SplitMonthHeaderDelegate old) =>
      old.group != group || old.summary != summary || old.extent != extent;
}
