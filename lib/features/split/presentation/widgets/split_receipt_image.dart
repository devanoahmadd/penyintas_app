import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_strings.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_dashed_divider.dart';

const double kSplitReceiptWidth = 360;

/// S-E2 — ±1.000 logical px (±3.000 px pada pixelRatio 3).
const double kSplitReceiptMaxHeight = 1000;

enum SplitReceiptTier { full, compact, minimal }

/// Deterministik dari jumlah penanggung — tanpa mengukur piksel (S-E2).
SplitReceiptTier splitReceiptTierFor(SplitShareContent c) {
  if (c.mode == SplitMode.equal) return SplitReceiptTier.minimal;
  if (c.sharerCount <= kSplitPngFullMaxSharers) return SplitReceiptTier.full;
  if (c.sharerCount <= kSplitPngCompactMaxSharers) {
    return SplitReceiptTier.compact;
  }
  return SplitReceiptTier.minimal;
}

/// "(yang bayar)" → "YANG BAYAR" (§5.2) — dari string share, bukan copy baru.
String splitPaidTagUpper(String paidTag) => String.fromCharCodes(
  paidTag.runes.where((r) => r != 0x28 && r != 0x29),
).trim().toUpperCase();

/// Gambar P1 "Struk minimal" — SELALU terang, lebar tetap, flat (§5.2).
///
/// Pilihan C (disetujui pemilik): garis putus & menu & daftar nama `mutedLight`,
/// nominal per orang JBM 600. Tak membaca `Theme` — dasar gambar tak boleh
/// ikut mode gelap aplikasi.
class SplitReceiptImage extends StatelessWidget {
  const SplitReceiptImage({
    super.key,
    required this.content,
    required this.strings,
    required this.wordmark,
  });

  final SplitShareContent content;
  final SplitShareStrings strings;
  final String wordmark;

  @override
  Widget build(BuildContext context) {
    final tier = splitReceiptTierFor(content);
    final rata = content.mode == SplitMode.equal;
    return Container(
      width: kSplitReceiptWidth,
      decoration: const BoxDecoration(color: AppColors.bgLight),
      padding: const EdgeInsets.all(AppSpacing.xl),
      // Gaya dasar sendiri: tanpa ini teks mewarisi DefaultTextStyle sekitar
      // (tanpa Material = garis bawah kuning; dengan tema = letterSpacing lain).
      child: DefaultTextStyle(
        style: const TextStyle(
          color: AppColors.textLight,
          decoration: TextDecoration.none,
          letterSpacing: 0,
          wordSpacing: 0,
          fontStyle: FontStyle.normal,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              content.date.toUpperCase(),
              style: AppTextStyles.caption.copyWith(
                color: AppColors.mutedLight,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              content.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.h3.copyWith(color: AppColors.textLight),
            ),
            const SizedBox(height: AppSpacing.md),
            _garis(),
            const SizedBox(height: AppSpacing.md),
            if (rata) ..._rata() else ..._orang(tier),
            const SizedBox(height: AppSpacing.md),
            _garis(),
            const SizedBox(height: AppSpacing.md),
            if (!rata) _angkaBesar(content.totalLine, AppTextStyles.numericMd),
            if (content.feesLine case final f?) _kecil(f),
            if (content.paidByLine case final p?) _kecil(p),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                SvgPicture.asset(
                  'assets/images/logo-m7.svg',
                  width: 24,
                  height: 24,
                ),
                const SizedBox(
                  width: AppSpacing.md,
                ), // clear-space ½ tinggi logo
                Text(wordmark, style: _pjsTebal(AppTextStyles.h3)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// `copyWith(fontWeight:)` tak mengganti `fontFamily` varian (mis.
  /// "PlusJakartaSans_600"), jadi glyph lama tetap dipakai. Gaya tebal dibangun
  /// ulang lewat google_fonts agar berkas weight yang dibundel yang termuat.
  TextStyle _pjsTebal(TextStyle dasar) => GoogleFonts.plusJakartaSans(
    textStyle: dasar,
    fontWeight: FontWeight.w700,
    color: AppColors.textLight,
  );

  Widget _garis() => const SplitDashedDivider(color: AppColors.mutedLight);

  /// Angka besar satu baris: diperkecil proporsional bila terlalu lebar,
  /// tak pernah dipotong (Rp 1.000.000.000 di JBM 24 > lebar isi).
  Widget _angkaBesar(String teks, TextStyle dasar) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      teks,
      style: GoogleFonts.jetBrainsMono(
        textStyle: dasar,
        fontWeight: FontWeight.w700,
        color: AppColors.textLight,
      ),
    ),
  );

  Widget _kecil(String teks) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs),
    child: Text(
      teks,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSoftLight),
    ),
  );

  List<Widget> _orang(SplitReceiptTier tier) {
    final jarak = tier == SplitReceiptTier.full ? AppSpacing.md : AppSpacing.xs;
    return [
      for (var i = 0; i < content.people.length; i++) ...[
        if (i > 0) SizedBox(height: jarak),
        _baris(content.people[i], tier),
      ],
    ];
  }

  /// Nama (dan tag pembayar di bawahnya) yang mengalah; nominal selalu utuh.
  Widget _baris(SplitShareLine line, SplitReceiptTier tier) {
    final full = tier == SplitReceiptTier.full;
    final menu = tier != SplitReceiptTier.minimal ? line.items : null;
    final gayaNama = (full ? AppTextStyles.body : AppTextStyles.bodySmall)
        .copyWith(color: AppColors.textLight);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    line.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaNama,
                  ),
                  if (line.isPayer)
                    Text(
                      splitPaidTagUpper(strings.paidTag),
                      // Strut = metrik nama: garis dasar tag SAMA dengan nama,
                      // sehingga garis dasar Wrap (yang diambil dari anak
                      // tertinggi) tetap sejajar dengan nominal.
                      strutStyle: StrutStyle.fromTextStyle(
                        gayaNama,
                        forceStrutHeight: true,
                      ),
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              line.amount,
              style: GoogleFonts.jetBrainsMono(
                textStyle: AppTextStyles.numericSm,
                fontWeight: FontWeight.w600,
                color: AppColors.textLight,
              ),
            ),
          ],
        ),
        if (menu != null)
          Text(
            menu,
            maxLines: full ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.mutedLight,
            ),
          ),
      ],
    );
  }

  List<Widget> _rata() {
    return [
      Text(
        content.totalLine,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: _pjsTebal(AppTextStyles.h3),
      ),
      if (content.perPersonLine case final p?) ...[
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            p,
            style: AppTextStyles.numericMd.copyWith(color: AppColors.textLight),
          ),
        ),
      ],
      if (content.people.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sm),
        ..._orang(SplitReceiptTier.minimal),
      ],
      if (content.namesLine case final n?) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(
          n,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.mutedLight),
        ),
      ],
    ];
  }
}
