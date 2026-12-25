import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/app_lock/presentation/cubit/app_lock_cubit.dart';
import 'package:penyintas_app/features/app_lock/presentation/cubit/app_lock_state.dart';
import 'package:penyintas_app/features/auth/presentation/bloc/auth_bloc.dart';

/// Memblokir seluruh app selama logout atau hapus akun berjalan: catatan yang
/// ditulis di tengah sapuan akan hilang. Dipasang di dalam `AppLockGate`,
/// supaya layar kunci tetap di atasnya.
class SignOutOverlay extends StatefulWidget {
  const SignOutOverlay({super.key, required this.child});

  final Widget child;

  /// Teks putih di atasnya tetap ≥ 4,5:1 walau layar di bawahnya putih.
  static const latar = Color(0xB3000000);

  /// `null` = tanpa indikator, karena sheet hapus akun punya sendiri.
  static String? _teks(AppLocalizations l10n, AuthState s) => switch (s) {
    SignOutInProgress() => l10n.signOutInProgress,
    DeleteAccountInProgress(finalizing: true) => l10n.deletionFinalizing,
    _ => null,
  };

  static String? _pesanAkhir(
    AppLocalizations l10n,
    AuthState sebelum,
    AuthState kini,
  ) => switch ((sebelum, kini)) {
    (SignOutInProgress(), AuthError(:final message)) => message,
    (DeleteAccountInProgress(finalizing: true), Unauthenticated()) =>
      l10n.deletionFinalized,
    _ => null,
  };

  static bool aktif(AuthState s) =>
      s is SignOutInProgress || s is DeleteAccountInProgress;

  @override
  State<SignOutOverlay> createState() => _SignOutOverlayState();
}

class _SignOutOverlayState extends State<SignOutOverlay>
    with WidgetsBindingObserver {
  String? _pesan;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Menelan Back. `PopScope` tidak bekerja di atas Router; alasannya ada di
  /// `AppLockGate.didPopRoute`.
  @override
  Future<bool> didPopRoute() async =>
      mounted && SignOutOverlay.aktif(context.read<AuthBloc>().state);

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (sebelum, kini) {
        _pesan = SignOutOverlay._pesanAkhir(context.l10n, sebelum, kini);
        return _pesan != null;
      },
      listener: (context, state) {
        // Layar kunci menampilkan galatnya sendiri.
        if (context.read<AppLockCubit>().state is AppLockLocked) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_pesan!)));
      },
      builder: (context, state) {
        final aktif = SignOutOverlay.aktif(state);
        final teks = SignOutOverlay._teks(context.l10n, state);
        // Pembungkusnya selalu ada, supaya Router di bawahnya tidak dibuat
        // ulang saat lapisan muncul.
        return Stack(
          children: [
            ExcludeSemantics(
              excluding: aktif,
              child: ExcludeFocus(
                excluding: aktif,
                child: AbsorbPointer(absorbing: aktif, child: widget.child),
              ),
            ),
            if (teks != null) Positioned.fill(child: _SedangKeluar(teks)),
          ],
        );
      },
    );
  }
}

class _SedangKeluar extends StatelessWidget {
  const _SedangKeluar(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (_, nilai, child) => Opacity(opacity: nilai, child: child),
      child: Material(
        color: SignOutOverlay.latar,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Colors.white),
                  const SizedBox(height: AppSpacing.lg),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      teks,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body.copyWith(color: Colors.white),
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
