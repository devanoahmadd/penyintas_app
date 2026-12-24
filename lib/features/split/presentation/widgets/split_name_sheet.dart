import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_text_input_formatter.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_field.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// Membuka sheet nama; hasilnya nama ter-trim atau null bila dibatalkan.
Future<String?> showSplitNameSheet(
  BuildContext context, {
  required Future<List<String>> suggestions,
  required Set<String> takenKeys,
  required Set<String> selfKeys,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: (_) => SplitNameSheet(
    suggestions: suggestions,
    takenKeys: takenKeys,
    selfKeys: selfKeys,
  ),
);

/// Sheet "+ nama" (§4.3) dengan saran dari 50 split terbaru (S-C6).
class SplitNameSheet extends StatefulWidget {
  const SplitNameSheet({
    super.key,
    required this.suggestions,
    required this.takenKeys,
    required this.selfKeys,
  });

  final Future<List<String>> suggestions;

  /// `nameKey` teman yang sudah ada di draft.
  final Set<String> takenKeys;

  /// `selfNameKeysFor(meName)` — semua terjemahan "Aku" + displayName (N6, C5).
  final Set<String> selfKeys;

  @override
  State<SplitNameSheet> createState() => _SplitNameSheetState();
}

class _SplitNameSheetState extends State<SplitNameSheet> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// null = sah (atau kosong — tombol nonaktif tanpa pesan).
  String? _galat(String mentah) {
    final l10n = context.l10n;
    final t = cleanText(mentah); // V7
    if (t.isEmpty) return null;
    if (!fitsParticipantName(t)) return l10n.splitTextTooLong;
    // #304 — bandingkan bentuk yang TAMPIL di teks bagikan: "Raka*" = "Raka".
    final k = _kunciTampil(t);
    if (k.isEmpty) return l10n.splitNameNoText;
    if (widget.selfKeys.map(_kunciTampil).contains(k)) {
      return l10n.splitNameSameAsYou(t);
    }
    if (widget.takenKeys.map(_kunciTampil).contains(k)) {
      return l10n.splitNameDuplicate(t);
    }
    return null;
  }

  static String _kunciTampil(String s) => nameKey(SplitShareFormatter.clean(s));

  void _kirim(String mentah) {
    final t = cleanText(mentah); // V7
    if (t.isEmpty || _galat(t) != null) {
      setState(() {});
      return;
    }
    Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final textSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final galat = _galat(_ctrl.text);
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
                Text(l10n.splitNameSheetTitle, style: AppTextStyles.h3),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _ctrl,
                  autofocus: true,
                  maxLines: 1,
                  textInputAction: TextInputAction.done,
                  inputFormatters: const [SplitTextInputFormatter()], // V7
                  decoration: splitFieldDecoration(context).copyWith(
                    hintText: l10n.splitNameHint,
                    errorText: galat,
                    // warn di bgLight di bawah 4,5:1 → teks galat pakai text*.
                    errorStyle: AppTextStyles.caption.copyWith(
                      color: textColor,
                    ),
                    errorMaxLines: 3,
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _kirim,
                ),
                FutureBuilder<List<String>>(
                  future: widget.suggestions,
                  builder: (context, snap) {
                    final saran = [
                      for (final n in snap.data ?? const <String>[])
                        // V21 — nama yang sama dengan namamu juga tak ditawarkan.
                        if (_galat(n) == null) n,
                    ];
                    if (saran.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.splitNameSuggestions,
                            style: AppTextStyles.caption.copyWith(
                              color: textSoft,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              for (final n in saran)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: ActionChip(
                                    side: BorderSide(
                                      color: isDark
                                          ? AppColors.mutedDark
                                          : AppColors.mutedLight,
                                    ),
                                    label: Text(n),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.padded,
                                    onPressed: () => _kirim(n),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: l10n.splitAddConfirm,
                  isEnabled: _ctrl.text.trim().isNotEmpty && galat == null,
                  onPressed: () => _kirim(_ctrl.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
