import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// Menahan app selama belum pasti apakah akunnya terhapus: catatan yang dibuat
/// sekarang bisa hilang bersama akunnya.
///
/// Pindah layar bukan urusan halaman ini; router mendengar [resolver] sendiri.
class AccountDeletionPendingPage extends StatefulWidget {
  const AccountDeletionPendingPage({
    super.key,
    required this.resolver,
    required this.onRetryDelete,
  });

  final AccountDeletionResolver resolver;
  final Future<void> Function(BuildContext context) onRetryDelete;

  @override
  State<AccountDeletionPendingPage> createState() =>
      _AccountDeletionPendingPageState();
}

class _AccountDeletionPendingPageState
    extends State<AccountDeletionPendingPage> {
  bool _melepas = false;
  bool _gagalLepas = false;

  Future<void> _kembali() async {
    final l10n = AppLocalizations.of(context);
    final setuju = await showDialog<bool>(
      context: context,
      builder: (c) {
        final warna = Theme.of(c).brightness == Brightness.dark
            ? AppColors.textDark
            : AppColors.textLight;
        Widget tombol(String label, bool hasil) => TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => Navigator.pop(c, hasil),
          child: Text(label, style: AppTextStyles.label.copyWith(color: warna)),
        );
        return AlertDialog(
          scrollable: true,
          title: Text(l10n.deletionPendingReleaseTitle),
          content: Text(l10n.deletionPendingReleaseBody),
          actions: [
            tombol(l10n.btnCancel, false),
            tombol(l10n.deletionPendingRelease, true),
          ],
        );
      },
    );
    if (setuju != true || !mounted) return;
    setState(() {
      _melepas = true;
      _gagalLepas = false;
    });
    final lepas = await widget.resolver.release();
    if (!mounted) return;
    setState(() {
      _melepas = false;
      _gagalLepas = !lepas;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Back tidak boleh menutup app di sini lalu dikira selesai.
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: ListenableBuilder(
                  listenable: widget.resolver,
                  builder: (context, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: _isi(context, isDark),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _isi(BuildContext context, bool isDark) {
    final l10n = AppLocalizations.of(context);
    final wait = widget.resolver.wait;
    final textMain = isDark ? AppColors.textDark : AppColors.textLight;
    final textSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final belumSelesai = wait == DeletionWait.incomplete;
    final (judul, isi) = switch (wait) {
      DeletionWait.unknown => (
        l10n.deletionPendingUnknownTitle,
        l10n.deletionPendingUnknownBody,
      ),
      DeletionWait.incomplete => (
        l10n.deletionPendingIncompleteTitle,
        l10n.deletionPendingIncompleteBody,
      ),
      // `none` hanya sekejap, sebelum router berpindah.
      DeletionWait.checking ||
      DeletionWait.none => (l10n.deletionPendingChecking, null),
    };

    return [
      ExcludeSemantics(
        child: SizedBox.square(
          dimension: 48,
          child: isi == null
              ? CircularProgressIndicator(
                  color: isDark ? AppColors.shoot : AppColors.primary,
                )
              : Icon(
                  belumSelesai
                      ? Icons.error_outline_rounded
                      : Icons.cloud_off_rounded,
                  color: AppColors.warn,
                  size: 48,
                ),
        ),
      ),
      const SizedBox(height: AppSpacing.xl),
      Semantics(
        header: true,
        liveRegion: true,
        child: Text(
          judul,
          textAlign: TextAlign.center,
          style: AppTextStyles.h2.copyWith(color: textMain),
        ),
      ),
      if (isi != null) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(
          isi,
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: textSoft),
        ),
      ],
      const SizedBox(height: AppSpacing.xxl),
      if (!belumSelesai)
        PrimaryButton(
          key: const Key('deletion_pending_retry'),
          label: l10n.deletionPendingRetry,
          isEnabled: isi != null,
          onPressed: widget.resolver.check,
        )
      else ...[
        PrimaryButton(
          key: const Key('deletion_pending_redo'),
          label: l10n.deletionPendingRedo,
          isEnabled: !_melepas,
          onPressed: () => widget.onRetryDelete(context),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          key: const Key('deletion_pending_release'),
          onPressed: _melepas ? null : _kembali,
          style: TextButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            foregroundColor: textMain,
            textStyle: AppTextStyles.label,
          ),
          child: Text(l10n.deletionPendingRelease, textAlign: TextAlign.center),
        ),
        if (_gagalLepas) ...[
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.deletionPendingReleaseFailed,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall.copyWith(color: textMain),
            ),
          ),
        ],
      ],
    ];
  }
}
