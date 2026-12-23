import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';

/// Satu item (kartu `card*`): nama + nominal bertap (ubah) dan baris avatar
/// penugasan. Nama peserta tampil DI BAWAH tiap avatar (keputusan pemilik:
/// inisial saja tak membedakan Rika dan Rina).
class SplitItemRow extends StatelessWidget {
  const SplitItemRow({
    super.key,
    required this.item,
    required this.sharers,
    required this.onToggle,
    required this.onEdit,
  });

  final SplitItem item;

  /// Peserta yang ikut menanggung (kandidat penugasan).
  final List<SplitParticipant> sharers;
  final ValueChanged<String> onToggle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final teks = isDark ? AppColors.textDark : AppColors.textLight;
    final soft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    String nama(SplitParticipant p) => p.isMe ? l10n.splitMe : p.name;
    final terpilih = [
      for (final p in sharers)
        if (item.assignees.contains(p.id)) nama(p),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onEdit,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              // Nominal dibatasi 60% lebar & menyusut (FittedBox) agar skala
              // teks 2,0 di 320dp tak overflow; nama mengisi sisanya.
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.body.copyWith(color: teks),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          formatRupiah(item.amount),
                          style: AppTextStyles.numericSm.copyWith(color: teks),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (item.assignees.isEmpty)
            // V8 — warna hanya di ikon (teks `caution` di card = 1,94:1).
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppColors.caution,
                    size: 16,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      l10n.splitItemUnassigned,
                      style: AppTextStyles.bodySmall.copyWith(color: soft),
                    ),
                  ),
                ],
              ),
            ),
          Semantics(
            container: true,
            label: l10n.splitItemAssignSemantics(
              item.name,
              terpilih.join(', '),
            ),
            child: Wrap(
              children: [
                for (final p in sharers)
                  _Avatar(
                    itemId: item.id,
                    peserta: p,
                    nama: nama(p),
                    dipilih: item.assignees.contains(p.id),
                    onTap: () => onToggle(p.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Sel avatar: bulatan 32 di area tap 48, nama di bawahnya (lebar 64).
/// Seluruh sel (termasuk teks nama) bisa diketuk.
class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.itemId,
    required this.peserta,
    required this.nama,
    required this.dipilih,
    required this.onTap,
  });

  final String itemId;
  final SplitParticipant peserta;
  final String nama;
  final bool dipilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final soft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final muted = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    final inisial = String.fromCharCodes(nama.runes.take(1)).toUpperCase();
    return Semantics(
      key: ValueKey('avatar-cell-$itemId-${peserta.id}'),
      container: true,
      button: true,
      selected: dipilih,
      label: nama, // nama lengkap, bukan inisial
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: 64,
        child: InkResponse(
          onTap: onTap,
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                key: ValueKey('avatar-$itemId-${peserta.id}'),
                width: 48,
                height: 48, // target tap ≥ 48dp walau bulatan visual 32
                child: Center(
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dipilih
                          ? (isDark ? AppColors.shoot : AppColors.primary)
                          : (isDark
                                ? AppColors.surfaceDark
                                : AppColors.surfaceLight),
                      // Tak terpilih: garis 1px muted (surface di atas card
                      // hanya 1,14:1 / 1,08:1).
                      border: dipilih ? null : Border.all(color: muted),
                    ),
                    child: Text(
                      inisial,
                      style: AppTextStyles.label.copyWith(
                        color: dipilih
                            ? (isDark ? AppColors.bgDark : Colors.white)
                            : (isDark
                                  ? AppColors.textDark
                                  : AppColors.textLight),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                nama,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySmall.copyWith(color: soft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
