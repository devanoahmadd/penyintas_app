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

typedef SplitTextSharer = Future<void> Function(String text, Rect? origin);

/// V24 — iPad melempar bila `sharePositionOrigin` kosong.
Future<void> shareSplitTextDefault(String text, Rect? origin) => SharePlus
    .instance
    .share(ShareParams(text: text, sharePositionOrigin: origin));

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
  /// Penjaga sekali-pakai: ketukan kedua sebelum rute selesai ditutup tak
  /// boleh mengirim ulang atau mem-pop rute di bawah sheet.
  bool _dipilih = false;

  /// Snapshot sekali (S-B6) — teks yang dikirim & disalin identik.
  String? _teks;

  Future<void> _kirim(String teks) async {
    if (_dipilih) return;
    _dipilih = true;
    final asal = splitShareOrigin(context); // V24 — SEBELUM pop
    Navigator.of(context).pop();
    // Galat shareText dibiarkan naik (tak ditelan): onShared tak dipanggil.
    await widget.shareText(teks, asal);
    widget.onShared?.call(SplitShareFormat.text);
  }

  void _kirimGambar() {
    if (_dipilih) return;
    _dipilih = true;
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
    if (_dipilih) return;
    _dipilih = true;
    final messenger = ScaffoldMessenger.of(context); // sebelum pop
    Navigator.of(context).pop();
    await Clipboard.setData(ClipboardData(text: teks));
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
