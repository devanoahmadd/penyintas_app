import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_image_capture.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_share_origin.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_image_preview_sheet.dart';
import 'package:share_plus/share_plus.dart';

/// §8.2 — `name` dikirim apa adanya sebagai parameter `format` telemetri.
enum SplitShareFormat { text, image, copy }

typedef SplitTextSharer =
    Future<ShareResult> Function(String text, Rect? origin);

/// V24 — iPad melempar bila `sharePositionOrigin` kosong.
Future<ShareResult> shareSplitTextDefault(String text, Rect? origin) =>
    SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    );

Future<void> showSplitShareSheet(
  BuildContext context, {
  required SplitRecord record,
  SplitTextSharer shareText = shareSplitTextDefault,
  SplitImageDeps imageDeps = const SplitImageDeps(),
  void Function(SplitShareFormat format)? onShared,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (_) => SplitShareSheet(
      record: record,
      shareText: shareText,
      imageDeps: imageDeps,
      onShared: onShared,
    ),
  );
}

class SplitShareSheet extends StatefulWidget {
  const SplitShareSheet({
    super.key,
    required this.record,
    required this.shareText,
    this.imageDeps = const SplitImageDeps(),
    this.onShared,
  });

  final SplitRecord record;
  final SplitTextSharer shareText;
  final SplitImageDeps imageDeps;
  final void Function(SplitShareFormat format)? onShared;

  @override
  State<SplitShareSheet> createState() => _SplitShareSheetState();
}

class _SplitShareSheetState extends State<SplitShareSheet> {
  /// Ketukan kedua selagi aksi berjalan / rute ditutup tak boleh mengirim
  /// ulang atau mem-pop rute di bawah sheet. Dibuka lagi bila aksi gagal
  /// atau dibatalkan.
  bool _dipilih = false;

  /// Kirim teks gagal → pesan DI DALAM sheet (SnackBar tertutup sheet modal).
  bool _galat = false;

  /// Snapshot sekali (S-B6) — teks yang dikirim & disalin identik.
  String? _teks;

  bool _mulai() {
    if (_dipilih) return false;
    setState(() {
      _dipilih = true;
      _galat = false; // pesan lama hilang saat dicoba lagi
    });
    return true;
  }

  /// Pop hanya bila rute sheet ini masih aktif: sheet yang sudah ditutup
  /// pengguna tak boleh membuat pop jatuh ke halaman di bawahnya.
  void _tutup() {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _kirim(String teks) async {
    if (!_mulai()) return;
    final asal = splitShareOrigin(context); // V24 — sebelum await
    final ShareResult hasil;
    try {
      hasil = await widget.shareText(teks, asal);
    } catch (_) {
      if (mounted) {
        setState(() {
          _dipilih = false;
          _galat = true;
        });
      }
      return;
    }
    // Dibatalkan pengguna: bukan berbagi, sheet tetap terbuka untuk pilih lagi.
    if (hasil.status == ShareResultStatus.dismissed) {
      if (mounted) setState(() => _dipilih = false);
      return;
    }
    _tutup();
    widget.onShared?.call(SplitShareFormat.text);
  }

  void _kirimGambar() {
    if (!_mulai()) return;
    final induk = Navigator.of(context);
    // Pratinjau dibuka dari halaman, bukan dari sheet yang sedang ditutup.
    final ctxInduk = induk.context;
    induk.pop();
    showSplitImagePreview(
      ctxInduk,
      record: widget.record,
      deps: widget.imageDeps,
      onShared: () => widget.onShared?.call(SplitShareFormat.image),
    );
  }

  Future<void> _salin(String teks, String pesan) async {
    if (!_mulai()) return;
    final messenger = ScaffoldMessenger.of(context); // sebelum pop
    try {
      await Clipboard.setData(ClipboardData(text: teks));
    } catch (_) {
      // Sheet tetap terbuka tanpa "disalin"; pengguna bisa mencoba lagi.
      if (mounted) setState(() => _dipilih = false);
      return;
    }
    _tutup();
    messenger.showSnackBar(SnackBar(content: Text(pesan)));
    widget.onShared?.call(SplitShareFormat.copy);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warnaTeks = isDark ? AppColors.textDark : AppColors.textLight;
    final teks = _teks ??= SplitShareFormatter.format(
      split: widget.record,
      s: L10nSplitShareStrings(l10n),
    );
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpacing.sm),
            // Di atas aksi: tetap terlihat saat daftar perlu digulir.
            if (_galat)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.splitShareTextFailed,
                    style: AppTextStyles.body.copyWith(
                      color: isDark
                          ? AppColors.textSoftDark
                          : AppColors.textSoftLight,
                    ),
                  ),
                ),
              ),
            ListTile(
              minTileHeight: 56,
              leading: Icon(Icons.send_outlined, color: warnaTeks),
              title: Text(
                l10n.splitShareSendText,
                style: AppTextStyles.body.copyWith(color: warnaTeks),
              ),
              onTap: () => _kirim(teks),
            ),
            ListTile(
              minTileHeight: 56,
              leading: Icon(Icons.image_outlined, color: warnaTeks),
              title: Text(
                l10n.splitShareSendImage,
                style: AppTextStyles.body.copyWith(color: warnaTeks),
              ),
              onTap: _kirimGambar,
            ),
            ListTile(
              minTileHeight: 56,
              leading: Icon(Icons.copy_outlined, color: warnaTeks),
              title: Text(
                l10n.splitShareCopy,
                style: AppTextStyles.body.copyWith(color: warnaTeks),
              ),
              onTap: () => _salin(teks, l10n.splitShareCopied),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
