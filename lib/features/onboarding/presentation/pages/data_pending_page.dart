import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// Tampil saat status akun di cloud BELUM DIKETAHUI (offline, server tidak
/// menjawab). Menggantikan form onboarding kosong, yang bila diisi akan menimpa
/// data cloud (#319).
///
/// Sengaja tidak tahu soal router: pindah layar terjadi sendiri begitu jawaban
/// cloud datang.
class DataPendingPage extends StatefulWidget {
  const DataPendingPage({
    super.key,
    required this.onRetry,
    required this.onSignOut,
  });

  final Future<void> Function() onRetry;
  final Future<void> Function(BuildContext context) onSignOut;

  @override
  State<DataPendingPage> createState() => _DataPendingPageState();
}

class _DataPendingPageState extends State<DataPendingPage> {
  bool _mencoba = false;
  bool _keluar = false;

  Future<void> _retry() async {
    if (_mencoba) return;
    setState(() => _mencoba = true);
    try {
      await widget.onRetry();
    } catch (_) {
      // Tetap di layar ini; pesannya sudah menyuruh mencoba lagi.
    } finally {
      if (mounted) setState(() => _mencoba = false);
    }
  }

  Future<void> _signOut() async {
    if (_keluar) return;
    setState(() => _keluar = true);
    try {
      await widget.onSignOut(context);
    } finally {
      if (mounted) setState(() => _keluar = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMain = isDark ? AppColors.textDark : AppColors.textLight;
    final textSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;

    return Scaffold(
      backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.cloud_off_rounded,
                      color: AppColors.warn,
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Semantics(
                    header: true,
                    child: Text(
                      loc.dataPendingTitle,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.h2.copyWith(color: textMain),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    loc.dataPendingBody,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body.copyWith(color: textSoft),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  PrimaryButton(
                    key: const Key('data_pending_retry'),
                    label: loc.dataPendingRetry,
                    isLoading: _mencoba,
                    isEnabled: !_keluar,
                    onPressed: _retry,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    key: const Key('data_pending_sign_out'),
                    onPressed: _keluar ? null : _signOut,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                      foregroundColor: textMain,
                      textStyle: AppTextStyles.label,
                    ),
                    child: Text(
                      loc.dataPendingSignOut,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
