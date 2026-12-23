import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';

/// Badge Riwayat — dibaca dari kolom `payloadState` & `isRecorded` (R1),
/// TANPA decode payload. `myShare == 0` + ok → tanpa badge (tak ada yang
/// bisa dicatat; tak menghakimi). V8 — TEKS selalu `textSoft*` (kontras ≥ 4,5
/// di `surface*`); warna status hanya di TITIK (warna bukan satu-satunya
/// pembawa makna — teksnya juga berbeda).
class SplitStatusBadge extends StatelessWidget {
  const SplitStatusBadge({super.key, required this.header});
  final SplitHeader header;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (String? teks, Color warna) = switch (header.payloadState) {
      SplitPayloadState.newerVersion => (l10n.splitBadgeNewer, AppColors.warn),
      SplitPayloadState.corrupt => (l10n.splitBadgeCorrupt, AppColors.warn),
      SplitPayloadState.ok when header.myShare == 0 => (
        null,
        AppColors.mutedLight,
      ),
      SplitPayloadState.ok when header.isRecorded => (
        l10n.splitBadgeRecorded,
        isDark ? AppColors.shoot : AppColors.primary,
      ),
      SplitPayloadState.ok => (
        l10n.splitBadgeUnrecorded,
        isDark ? AppColors.mutedDark : AppColors.mutedLight,
      ),
    };
    if (teks == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: AppSpacing.sm,
            height: AppSpacing.sm,
            decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              teks.toUpperCase(),
              style: AppTextStyles.caption.copyWith(
                color: isDark
                    ? AppColors.textSoftDark
                    : AppColors.textSoftLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
