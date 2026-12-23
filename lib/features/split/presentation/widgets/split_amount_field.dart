import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/widgets/common/amount_keypad.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// Baris nominal bertap (label + nilai) yang membuka sheet keypad.
/// `null` = "belum diisi" (ditampilkan "—"); 0 dari keypad dikirim sebagai null.
class SplitAmountField extends StatelessWidget {
  const SplitAmountField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;

  Future<void> _buka(BuildContext context) async {
    final hasil = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AmountSheet(label: label, awal: value ?? 0),
    );
    if (hasil != null) onChanged(hasil == 0 ? null : hasil);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final teks = isDark ? AppColors.textDark : AppColors.textLight;
    final soft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: () => _buka(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.body.copyWith(color: soft),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(
              value == null ? '—' : formatRupiah(value!),
              style: AppTextStyles.numericSm.copyWith(color: teks),
            ),
          ],
        ),
      ),
    );
  }
}

/// Isi sheet: tampilan nominal + [AmountKeypad] + tombol simpan.
class _AmountSheet extends StatefulWidget {
  const _AmountSheet({required this.label, required this.awal});

  final String label;
  final int awal;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late int _nominal = widget.awal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final teks = isDark ? AppColors.textDark : AppColors.textLight;
    return Container(
      decoration: BoxDecoration(
        // Panel keypad memakai surfaceAlt (aturan proyek).
        color: isDark ? AppColors.surfaceAltDark : AppColors.surfaceAltLight,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.label, style: AppTextStyles.h3),
              const SizedBox(height: AppSpacing.md),
              Text(
                formatRupiah(_nominal),
                style: AppTextStyles.numericMd.copyWith(color: teks),
              ),
              const SizedBox(height: AppSpacing.md),
              AmountKeypad(
                onKey: (k) =>
                    setState(() => _nominal = applyAmountKey(_nominal, k)),
                isDark: isDark,
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: l10n.btnSave,
                onPressed: () => Navigator.of(context).pop(_nominal),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
