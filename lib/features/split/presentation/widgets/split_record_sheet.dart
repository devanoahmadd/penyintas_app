import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/category_metadata.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// Membuka sheet "Catat bagianku"; hasilnya slug kategori terpilih atau null
/// bila dibatalkan. Tanggal mengikuti split dan tidak bisa diubah di sini.
Future<String?> showSplitRecordSheet(
  BuildContext context, {
  required List<CategoryEntity> categories,
  required String? initialCategory,
  required int dayKey,
  required int amount,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: (_) => SplitRecordSheet(
    categories: categories,
    initialCategory: initialCategory,
    dayKey: dayKey,
    amount: amount,
  ),
);

/// Sheet pilih kategori untuk mencatat bagianku sebagai pengeluaran.
class SplitRecordSheet extends StatefulWidget {
  const SplitRecordSheet({
    super.key,
    required this.categories,
    required this.initialCategory,
    required this.dayKey,
    required this.amount,
  });

  /// Hanya kategori expense (E25 — daftar kosong → tombol nonaktif).
  final List<CategoryEntity> categories;
  final String? initialCategory;

  /// Tanggal split `yyyymmdd` — hanya ditampilkan.
  final int dayKey;

  /// Bagianku — nominal yang akan dicatat (hanya ditampilkan).
  final int amount;

  @override
  State<SplitRecordSheet> createState() => _SplitRecordSheetState();
}

class _SplitRecordSheetState extends State<SplitRecordSheet> {
  late String? _terpilih = _awal();

  /// Default bila ada di daftar, jika tidak kategori pertama; kosong → null.
  String? _awal() {
    final slugs = [for (final c in widget.categories) c.slug];
    if (slugs.isEmpty) return null;
    final bawaan = widget.initialCategory;
    return bawaan != null && slugs.contains(bawaan) ? bawaan : slugs.first;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final textSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final latar = isDark ? AppColors.bgDark : AppColors.bgLight;
    final garis = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    final tanggal = DateFormat(
      'EEEE, d MMM y',
      l10n.locale.languageCode,
    ).format(localMidnightOf(widget.dayKey));
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: latar,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
        ),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SafeArea(
          top: false,
          // Isi bisa digulir: skala teks besar + banyak kategori tak overflow.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.splitRecordMyShare, style: AppTextStyles.h3),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  formatRupiah(widget.amount),
                  style: AppTextStyles.numericMd.copyWith(color: textColor),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.splitRecordCategory,
                  style: AppTextStyles.caption.copyWith(color: textSoft),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final c in widget.categories)
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: ChoiceChip(
                          label: Text(CategoryMetadata.resolveLabel(c, l10n)),
                          selected: _terpilih == c.slug,
                          // Gaya pil filter Transaksi: terpilih hijau + teks
                          // putih; lainnya sewarna latar bergaris muted*.
                          selectedColor: AppColors.primary,
                          backgroundColor: latar,
                          checkmarkColor: Colors.white,
                          side: BorderSide(
                            color: _terpilih == c.slug
                                ? AppColors.primary
                                : garis,
                          ),
                          labelStyle: TextStyle(
                            color: _terpilih == c.slug
                                ? Colors.white
                                : textColor,
                          ),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onSelected: (_) => setState(() => _terpilih = c.slug),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  tanggal,
                  style: AppTextStyles.body.copyWith(color: textColor),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.splitRecordDateNote,
                  style: AppTextStyles.caption.copyWith(color: textSoft),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: l10n.splitRecordSave,
                  isEnabled: _terpilih != null,
                  onPressed: () => Navigator.of(context).pop(_terpilih),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
