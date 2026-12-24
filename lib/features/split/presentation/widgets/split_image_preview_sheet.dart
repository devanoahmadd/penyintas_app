import 'dart:io';

import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/theme/app_theme.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_image_capture.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_share_cache.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_share_origin.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_receipt_image.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';
import 'package:share_plus/share_plus.dart';

/// §5.2 S-E3/S-E4 — pratinjau struk P1 + tombol Kirim.
Future<void> showSplitImagePreview(
  BuildContext context, {
  required SplitRecord record,
  SplitImageDeps deps = const SplitImageDeps(),
  void Function()? onShared,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final tinggiMaks = MediaQuery.sizeOf(context).height * 0.9;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
    constraints: BoxConstraints(maxHeight: tinggiMaks),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (_) =>
        SplitImagePreviewSheet(record: record, deps: deps, onShared: onShared),
  );
}

enum _Tahap { menyiapkan, siap, gagal }

class SplitImagePreviewSheet extends StatefulWidget {
  const SplitImagePreviewSheet({
    super.key,
    required this.record,
    required this.deps,
    this.onShared,
  });

  final SplitRecord record;
  final SplitImageDeps deps;
  final void Function()? onShared;

  @override
  State<SplitImagePreviewSheet> createState() => _SplitImagePreviewState();
}

class _SplitImagePreviewState extends State<SplitImagePreviewSheet> {
  final _kunci = GlobalKey(debugLabel: 'split-receipt-boundary');
  _Tahap _tahap = _Tahap.menyiapkan;
  bool _mengirim = false;
  bool _galat = false;
  SplitShareContent? _isi;

  @override
  void initState() {
    super.initState();
    widget.deps.prepare().then(
      (_) {
        if (mounted) setState(() => _tahap = _Tahap.siap);
      },
      onError: (Object _) {
        if (mounted) setState(() => _tahap = _Tahap.gagal);
      },
    );
  }

  Future<void> _kirim() async {
    if (_mengirim) return; // T29.8 — dicek & dipasang SEBELUM await pertama
    setState(() => _mengirim = true);
    setState(() => _galat = false); // pesan lama hilang saat dicoba lagi
    final asal = splitShareOrigin(context); // V24 — sebelum await
    File? berkas;
    try {
      final png = await widget.deps.capture(_kunci);
      final dir = await widget.deps.tempDir();
      // S-E3 — nama TANPA judul (judul bisa memuat nama orang).
      final nama = splitShareFileName(
        dayKey: widget.record.header.dayKey,
        sentAt: widget.deps.now(),
      );
      berkas = File('${dir.path}/$nama');
      await berkas.writeAsBytes(png, flush: true);
    } catch (_) {
      final tulis = berkas;
      if (tulis != null) await tulis.delete().catchError((_) => tulis);
      // Di DALAM sheet: SnackBar muncul di Scaffold di belakang sheet modal.
      if (mounted) {
        setState(() {
          _mengirim = false;
          _galat = true;
        });
      }
      return;
    }
    try {
      final hasil = await widget.deps.share(
        XFile(berkas.path, mimeType: 'image/png'),
        asal,
      );
      // Dibatalkan pengguna: bukan berbagi, pratinjau tetap terbuka.
      if (hasil.status == ShareResultStatus.dismissed) return;
      widget.onShared?.call();
      // Pop hanya bila rute sheet ini masih rute aktif: sheet yang sudah
      // ditutup pengguna (animasi tutup masih jalan) tak boleh membuat pop
      // jatuh ke halaman di bawahnya.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      // Pola report_page: galat share tak fatal.
    } finally {
      final hapus = berkas;
      await hapus.delete().catchError((_) => hapus);
      if (mounted) setState(() => _mengirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warnaTeks = isDark ? AppColors.textDark : AppColors.textLight;
    final warnaSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final warnaGaris = isDark ? AppColors.borderDark : AppColors.borderLight;
    final strings = L10nSplitShareStrings(l10n);
    final isi = _isi ??= SplitShareFormatter.content(
      split: widget.record,
      s: strings,
    );
    final ringkas = splitReceiptTierFor(isi) != SplitReceiptTier.full;

    final Widget badan;
    switch (_tahap) {
      case _Tahap.menyiapkan:
        badan = const Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        );
      case _Tahap.gagal:
        badan = Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Text(
            l10n.splitImageFailed,
            style: AppTextStyles.body.copyWith(color: warnaSoft),
          ),
        );
      case _Tahap.siap:
        // SingleChildScrollView, BUKAN ListView: ListView memangkas anak di
        // luar layar dan capture jadi terpotong.
        badan = SingleChildScrollView(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              // Struk sewarna sheet: garis tepi hanya di pratinjau (di LUAR
              // boundary), tak ikut ke gambar yang dikirim.
              child: DecoratedBox(
                key: const ValueKey('split-preview-frame'),
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border.all(color: warnaGaris),
                ),
                child: RepaintBoundary(
                  key: _kunci,
                  child: MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.noScaling),
                    child: Theme(
                      data: AppTheme.light,
                      child: SplitReceiptImage(
                        content: isi,
                        strings: strings,
                        wordmark: l10n.appName,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.splitPreviewTitle,
              style: AppTextStyles.h3.copyWith(color: warnaTeks),
            ),
            if (ringkas) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.splitPreviewCompactNote,
                style: AppTextStyles.body.copyWith(color: warnaSoft),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Flexible(child: badan),
            if (_galat) ...[
              const SizedBox(height: AppSpacing.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.splitImageFailed,
                  style: AppTextStyles.body.copyWith(color: warnaSoft),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(
              label: l10n.splitPreviewSend,
              isEnabled: _tahap == _Tahap.siap,
              isLoading: _mengirim,
              onPressed: _kirim,
            ),
          ],
        ),
      ),
    );
  }
}
