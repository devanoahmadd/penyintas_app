import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// #315 — Riwayat lokal kosong tetapi cloud belum pasti: sedang dimuat
/// ([onRetry] null) atau gagal. Jangan pernah menyamar jadi "belum ada".
class SplitRestoreState extends StatelessWidget {
  const SplitRestoreState({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ulang = onRetry;
    final gagal = ulang != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!gagal) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: AppSpacing.lg),
            ],
            Semantics(
              liveRegion: true,
              child: Text(
                gagal ? l10n.splitRestoreFailed : l10n.splitRestoreLoading,
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(
                  color: isDark
                      ? AppColors.textSoftDark
                      : AppColors.textSoftLight,
                ),
              ),
            ),
            if (ulang != null) ...[
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(label: l10n.splitRestoreRetry, onPressed: ulang),
            ],
          ],
        ),
      ),
    );
  }
}
