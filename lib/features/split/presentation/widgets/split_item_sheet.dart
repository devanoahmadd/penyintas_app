import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_text_input_formatter.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_field.dart';
import 'package:penyintas_app/widgets/common/amount_keypad.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// Hasil sheet item: nama + nominal, atau permintaan hapus (mode ubah).
class SplitItemSheetResult {
  const SplitItemSheetResult({
    required this.name,
    required this.amount,
    required this.delete,
  });
  final String name;
  final int amount;

  /// "Hapus item" ditekan (mode ubah).
  final bool delete;
}

Future<SplitItemSheetResult?> showSplitItemSheet(
  BuildContext context, {
  SplitItem? initial,
}) => showModalBottomSheet<SplitItemSheetResult>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: (_) => SplitItemSheet(initial: initial),
);

/// Sheet tambah/ubah item: nama + nominal lewat [AmountKeypad].
class SplitItemSheet extends StatefulWidget {
  const SplitItemSheet({super.key, this.initial});

  final SplitItem? initial;

  @override
  State<SplitItemSheet> createState() => _SplitItemSheetState();
}

class _SplitItemSheetState extends State<SplitItemSheet> {
  late final TextEditingController _ctrl;
  late int _nominal;
  bool _tampilkanGalatNominal = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initial?.name ?? '');
    _nominal = widget.initial?.amount ?? 0;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _nominalSah =>
      _nominal >= kSplitItemAmountMin && _nominal <= kSplitItemAmountMax;

  void _kirim() {
    final t = cleanText(_ctrl.text); // V7
    if (t.isEmpty || !fitsItemName(t)) {
      setState(() {});
      return;
    }
    if (!_nominalSah) {
      setState(() => _tampilkanGalatNominal = true);
      return;
    }
    Navigator.of(
      context,
    ).pop(SplitItemSheetResult(name: t, amount: _nominal, delete: false));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final textSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final initial = widget.initial;
    final t = cleanText(_ctrl.text);
    final namaGalat = t.isNotEmpty && !fitsItemName(t)
        ? l10n.splitTextTooLong
        : null;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.bgDark : AppColors.bgLight,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
        ),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SafeArea(
          top: false,
          // Isi bisa digulir: keyboard + skala teks besar tak boleh overflow.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  initial == null
                      ? l10n.splitItemSheetTitle
                      : l10n.splitItemSheetTitleEdit,
                  style: AppTextStyles.h3,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _ctrl,
                  maxLines: 1,
                  textInputAction: TextInputAction.next,
                  inputFormatters: const [SplitTextInputFormatter()], // V7
                  decoration: splitFieldDecoration(context).copyWith(
                    labelText: l10n.splitItemNameHint,
                    // Contoh memuat jumlah: tak ada isian kuantitas, harga =
                    // total baris. Label selalu di atas supaya contoh terlihat.
                    hintText: l10n.splitItemNameExample,
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    errorText: namaGalat,
                    // warn di bgLight di bawah 4,5:1 → teks galat pakai text*.
                    errorStyle: AppTextStyles.caption.copyWith(
                      color: textColor,
                    ),
                    errorMaxLines: 3,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.splitItemAmountLabel,
                  style: AppTextStyles.caption.copyWith(color: textSoft),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  formatRupiah(_nominal),
                  style: AppTextStyles.numericMd.copyWith(color: textColor),
                ),
                if (_tampilkanGalatNominal && !_nominalSah)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 16,
                          color: AppColors.warn,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            l10n.splitItemAmountInvalid(
                              formatRupiah(kSplitItemAmountMin),
                              formatRupiah(kSplitItemAmountMax),
                            ),
                            style: AppTextStyles.caption.copyWith(
                              color: textColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                AmountKeypad(
                  onKey: (k) => setState(() {
                    _nominal = applyAmountKey(_nominal, k);
                  }),
                  isDark: isDark,
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: initial == null ? l10n.splitAddConfirm : l10n.btnSave,
                  isEnabled: t.isNotEmpty && namaGalat == null,
                  onPressed: _kirim,
                ),
                if (initial != null)
                  // Koreksi desain: teks `text*` (warn di bgLight di bawah 4,5:1),
                  // isyarat bahaya dibawa ikon `warn`.
                  Align(
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppColors.warn,
                      ),
                      label: Text(
                        l10n.splitItemDelete,
                        style: AppTextStyles.body.copyWith(color: textColor),
                      ),
                      onPressed: () => Navigator.of(context).pop(
                        SplitItemSheetResult(
                          name: initial.name,
                          amount: initial.amount,
                          delete: true,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
