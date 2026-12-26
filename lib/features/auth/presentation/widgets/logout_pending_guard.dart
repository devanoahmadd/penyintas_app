import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/auth/presentation/bloc/auth_bloc.dart';

/// Satu pintu keluar akun: periksa perubahan yang belum terkirim, lalu minta `AuthBloc` keluar.
/// Dialog konfirmasi biasa tetap urusan layar pemanggil.
Future<void> mintaKeluar(
  BuildContext context, {
  required UnsentChanges changes,
}) async {
  if (!await confirmLogoutWithPendingSync(context, changes: changes)) return;
  if (!context.mounted) return;
  context.read<AuthBloc>().add(const SignOutRequested());
}

enum _PilihanLogout { tunggu, cobaLagi, keluar }

/// §6.4f + P3 + V14 — sapuan logout menghapus `SyncQueue`; tanpa peringatan,
/// delete yang belum terkirim membuat data hidup lagi di login berikut dan
/// perubahan yang belum naik hilang tanpa jejak — di SEMUA fitur. `true` =
/// lanjutkan logout. Hapus akun TIDAK memakai ini (data cloud ikut terhapus).
///
/// Selama pengiriman berjalan (sampai [batas]) tampil dialog progres modal agar
/// pengguna tak melihat layar diam atau mengetuk ulang. Dialog peringatan dan
/// progres memakai navigator root yang sama dengan `showDialog` bawaan.
Future<bool> confirmLogoutWithPendingSync(
  BuildContext context, {
  required UnsentChanges changes,
  Duration batas = const Duration(seconds: 5),
}) async {
  final nav = Navigator.of(context, rootNavigator: true);

  Future<bool> masihAda() async {
    Route<void>? rute;
    if (context.mounted) {
      rute = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
      unawaited(nav.push(rute));
    }
    try {
      try {
        await changes.trySend().timeout(batas);
      } catch (_) {
        // Offline / timeout / galat apa pun: jangan jebak pengguna — tetap
        // periksa lagi, yang belum terkirim akan dilaporkan jujur.
      }
      try {
        return await changes.hasAny();
      } catch (_) {
        return true; // tak bisa memastikan → anggap masih ada, tampilkan dialog
      }
    } finally {
      // Tutup persis rute ini, bukan pop buta.
      if (rute != null && rute.isActive) nav.removeRoute(rute);
    }
  }

  while (await masihAda()) {
    if (!context.mounted) return false;
    final l10n = context.l10n;
    final pilihan = await showDialog<_PilihanLogout>(
      context: context,
      builder: (c) {
        final warna = Theme.of(c).brightness == Brightness.dark
            ? AppColors.textDark
            : AppColors.textLight;
        const minTombol = Size(64, 48);
        return AlertDialog(
          scrollable: true,
          title: Text(l10n.logoutPendingTitle),
          content: Text(l10n.logoutPendingBody),
          actions: [
            // V14 — jalan maju selain "keluar & kehilangan perubahan".
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: minTombol,
              ),
              onPressed: () => Navigator.pop(c, _PilihanLogout.cobaLagi),
              child: Text(
                l10n.logoutPendingRetry,
                style: AppTextStyles.label.copyWith(color: Colors.white),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: minTombol),
              onPressed: () => Navigator.pop(c, _PilihanLogout.tunggu),
              child: Text(
                l10n.logoutPendingWait,
                style: AppTextStyles.label.copyWith(color: warna),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: minTombol),
              onPressed: () => Navigator.pop(c, _PilihanLogout.keluar),
              icon: const Icon(Icons.logout_rounded, color: AppColors.warn),
              label: Text(
                l10n.logoutPendingLeave,
                style: AppTextStyles.label.copyWith(color: warna),
              ),
            ),
          ],
        );
      },
    );
    switch (pilihan) {
      case _PilihanLogout.keluar:
        return true;
      case _PilihanLogout.cobaLagi:
        continue; // kirim ulang + periksa ulang
      case _PilihanLogout.tunggu:
      case null:
        return false;
    }
  }
  return true;
}
