import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';

/// Tinggi minimum header bulan (dp).
const double _tinggiMinHeader = 40;

/// Tinggi header = max(40, tinggi teks menurut skala teks pengguna + 2×`sm`),
/// bukan 40 tetap — supaya skala 2,0 tak memotong teks. Task 30 menambah
/// segmen ringkasan dan menaikkan tinggi.
double splitMonthHeaderExtent(BuildContext context) {
  final gaya = AppTextStyles.caption;
  final teks =
      MediaQuery.textScalerOf(context).scale(gaya.fontSize ?? 12) *
      (gaya.height ?? 1);
  final butuh = teks + 2 * AppSpacing.sm;
  return butuh > _tinggiMinHeader ? butuh : _tinggiMinHeader;
}

/// Header section bulan: caption `textSoft*` di latar `bg*` solid (agar baris
/// yang digulir di bawahnya tak tembus pandang saat header menempel).
class SplitMonthHeader extends StatelessWidget {
  const SplitMonthHeader({super.key, required this.group});
  final SplitMonthGroup group;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bulan = DateTime(group.monthKey ~/ 100, group.monthKey % 100);
    final teks = DateFormat(
      'MMMM y',
      context.l10n.locale.languageCode,
    ).format(bulan).toUpperCase();
    return Container(
      color: isDark ? AppColors.bgDark : AppColors.bgLight,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      alignment: Alignment.centerLeft,
      child: Semantics(
        header: true,
        child: Text(
          teks,
          // Satu baris: tinggi delegate dihitung untuk satu baris teks.
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(
            color: isDark ? AppColors.textSoftDark : AppColors.textSoftLight,
          ),
        ),
      ),
    );
  }
}

/// Delegate header menempel (`pinned`). Tinggi tetap per-build (`extent`),
/// dihitung pemanggil dari skala teks.
class SplitMonthHeaderDelegate extends SliverPersistentHeaderDelegate {
  const SplitMonthHeaderDelegate({required this.group, required this.extent});
  final SplitMonthGroup group;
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
  ) => SplitMonthHeader(group: group);

  @override
  bool shouldRebuild(covariant SplitMonthHeaderDelegate old) =>
      old.group != group || old.extent != extent;
}
