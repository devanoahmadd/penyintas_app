import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/services/split_display_title.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_status_badge.dart';

/// Satu baris Riwayat: kartu `card*` (tanpa shadow) berisi judul + tanggal di
/// kiri, "Bagianmu" + badge di kanan. Dibaca pembaca layar sebagai SATU simpul
/// (judul → tanggal → bagianmu → status). Tinggi memakai `minHeight` agar
/// skala teks besar tidak overflow.
class SplitHistoryRow extends StatelessWidget {
  const SplitHistoryRow({super.key, required this.header});
  final SplitHeader header;

  /// Batas lebar kolom kanan (nominal tak dipotong, judul yang mengalah).
  static const double _batasKanan = 0.6;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warnaTeks = isDark ? AppColors.textDark : AppColors.textLight;
    final warnaSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final bentuk = BorderRadius.circular(AppRadius.md);
    final judul = splitDisplayTitle(
      title: header.title,
      dayKey: header.dayKey,
      s: L10nSplitShareStrings(l10n),
    );
    final tanggal = DateFormat(
      'd MMM',
      l10n.locale.languageCode,
    ).format(localMidnightOf(header.dayKey));

    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        bottom: AppSpacing.sm,
      ),
      child: MergeSemantics(
        child: Material(
          color: isDark ? AppColors.cardDark : AppColors.cardLight,
          borderRadius: bentuk,
          child: InkWell(
            borderRadius: bentuk,
            onTap: () => context.push('/split/${header.id}'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: LayoutBuilder(
                  builder: (context, c) => Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              judul,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.body.copyWith(
                                color: warnaTeks,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              tanggal,
                              style: AppTextStyles.caption.copyWith(
                                color: warnaSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: c.maxWidth * _batasKanan,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (header.myShare > 0) ...[
                              Text(
                                l10n.splitRowShare(
                                  formatRupiah(header.myShare),
                                ),
                                textAlign: TextAlign.end,
                                style: AppTextStyles.numericSm.copyWith(
                                  color: warnaTeks,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                            ],
                            SplitStatusBadge(header: header),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
