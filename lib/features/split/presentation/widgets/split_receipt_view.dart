import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_dashed_divider.dart';

/// Rincian per penanggung bergaya struk (P1). Angka SELALU dari snapshot
/// `result` — tak pernah dihitung ulang (S-B6).
class SplitReceiptView extends StatelessWidget {
  const SplitReceiptView({super.key, required this.record});
  final SplitRecord record;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    // Catatan desain: teks sekunder di atas kartu = textSoft*, bukan muted*.
    final textSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final garis = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    final konten = SplitShareFormatter.content(
      split: record,
      s: L10nSplitShareStrings(l10n),
    );
    final baris = _baris(konten, l10n.splitMe);
    final footer = <String>[
      konten.totalLine,
      ?konten.feesLine,
      ?konten.paidByLine,
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < baris.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _BarisOrang(
              baris: baris[i],
              tagPembayar: l10n.splitSharePaidTag,
              textColor: textColor,
              textSoft: textSoft,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          SplitDashedDivider(color: garis),
          const SizedBox(height: AppSpacing.lg),
          for (var i = 0; i < footer.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.xs),
            Text(
              footer[i],
              style: AppTextStyles.bodySmall.copyWith(color: textSoft),
            ),
          ],
        ],
      ),
    );
  }

  /// Per item: baris share apa adanya (satu sumber, R6). Rata: `people` hanya
  /// memuat pengecualian (L2), jadi baris dirakit dari snapshot untuk SEMUA
  /// penanggung — non-pembayar urut input, pembayar terakhir.
  List<SplitShareLine> _baris(SplitShareContent konten, String namaAkuBawaan) {
    if (record.payload.draft.mode == SplitMode.itemized) return konten.people;
    final d = record.payload.draft;
    final r = record.payload.result;
    String nama(SplitParticipant p) {
      if (!p.isMe) return p.name;
      final aku = (r.meName ?? namaAkuBawaan).trim();
      return aku.isEmpty ? namaAkuBawaan : aku;
    }

    final pembayar = d.participants.firstWhere((p) => p.id == d.payerId);
    final urut = [
      for (final p in d.participants)
        if (p.id != d.payerId) p,
      pembayar,
    ];
    return [
      for (final p in urut)
        if (r.shares.containsKey(p.id))
          SplitShareLine(
            name: nama(p),
            amount: formatRupiah(r.shares[p.id]!),
            isPayer: p.id == pembayar.id,
          ),
    ];
  }
}

class _BarisOrang extends StatelessWidget {
  const _BarisOrang({
    required this.baris,
    required this.tagPembayar,
    required this.textColor,
    required this.textSoft,
  });

  final SplitShareLine baris;
  final String tagPembayar;
  final Color textColor;
  final Color textSoft;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wrap: nominal turun ke baris sendiri bila nama panjang / skala teks
        // besar — tak pernah terpotong atau overflow. Lebar penuh: tanpa ini
        // Wrap menyusut selebar isi dan nominal tak rata kanan.
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    baris.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body.copyWith(color: textColor),
                  ),
                  if (baris.isPayer)
                    Text(
                      tagPembayar,
                      style: AppTextStyles.caption.copyWith(color: textSoft),
                    ),
                ],
              ),
              Text(
                baris.amount,
                textAlign: TextAlign.end,
                style: AppTextStyles.numericSm.copyWith(color: textColor),
              ),
            ],
          ),
        ),
        if (baris.items != null && baris.items!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            baris.items!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodySmall.copyWith(color: textSoft),
          ),
        ],
      ],
    );
  }
}
