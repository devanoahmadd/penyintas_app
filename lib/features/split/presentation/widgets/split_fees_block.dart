import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_amount_field.dart';

final _persen = RegExp(r'^(\d{1,3})(?:[.,](\d{1,2}))?$');

/// Input persen pengguna → basis-poin `int` (tanpa double). "11,5" → 1150.
/// Kosong → 0. Lebih dari 2 desimal / bukan angka → null (field menampilkan
/// galat; nilai bloc tak berubah).
int? parsePercentToBp(String input) {
  final t = input.trim();
  if (t.isEmpty) return 0;
  final m = _persen.firstMatch(t);
  if (m == null) return null;
  final utuh = int.parse(m.group(1)!);
  final pecahan = int.parse((m.group(2) ?? '0').padRight(2, '0'));
  return utuh * 100 + pecahan;
}

/// Blok biaya mode Per item: PPN, Service, Diskon, "Total di struk" (S-B4).
///
/// V9 — `StatefulWidget`: controller diisi SEKALI dari state (mode Edit);
/// tak disinkronkan ulang tiap rebuild supaya kursor tak melompat.
class SplitFeesBlock extends StatefulWidget {
  const SplitFeesBlock({super.key, required this.state, required this.onEvent});

  final SplitEditorState state;
  final ValueChanged<SplitEditorEvent> onEvent;

  @override
  State<SplitFeesBlock> createState() => _SplitFeesBlockState();
}

class _SplitFeesBlockState extends State<SplitFeesBlock> {
  final _tax = TextEditingController();
  final _service = TextEditingController();
  bool _terisi = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_terisi) return;
    _terisi = true;
    // Locale baru bisa dibaca di sini (bukan initState).
    final tag = Localizations.localeOf(context).languageCode;
    final s = widget.state;
    _tax.text = s.taxBp == 0 ? '' : SplitShareFormatter.percent(s.taxBp, tag);
    _service.text = s.serviceBp == 0
        ? ''
        : SplitShareFormatter.percent(s.serviceBp, tag);
  }

  @override
  void dispose() {
    _tax.dispose();
    _service.dispose();
    super.dispose();
  }

  Widget _kolomPersen({
    required TextEditingController ctrl,
    required String label,
    required ValueChanged<int> onBp,
    required bool galatRentang,
    required Color warnaTeks,
  }) {
    final l10n = context.l10n;
    final mentah = ctrl.text;
    final tak = parsePercentToBp(mentah) == null;
    final galat = tak || galatRentang ? l10n.splitPercentHint : null;
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(
        labelText: label,
        suffixText: '%',
        errorText: galat,
        // warn di surface 2,31:1 → teks galat pakai text*.
        errorStyle: AppTextStyles.caption.copyWith(color: warnaTeks),
        errorMaxLines: 3,
      ),
      onChanged: (v) {
        final bp = parsePercentToBp(v);
        if (bp != null) onBp(bp);
        setState(() {}); // segarkan galat lokal (input > 2 desimal)
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = widget.state;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final teks = isDark ? AppColors.textDark : AppColors.textLight;
    final soft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final alasan = s.result.invalidReasons;
    // S-B4 — saat override aktif, persen & diskon tak dipakai.
    final redup = s.overrideActive ? 0.5 : 1.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Opacity(
          opacity: redup,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _kolomPersen(
                ctrl: _tax,
                label: l10n.splitTaxLabel,
                onBp: (bp) => widget.onEvent(SplitTaxChanged(bp)),
                galatRentang: alasan.contains(SplitInvalidReason.taxOutOfRange),
                warnaTeks: teks,
              ),
              const SizedBox(height: AppSpacing.md),
              _kolomPersen(
                ctrl: _service,
                label: l10n.splitServiceLabel,
                onBp: (bp) => widget.onEvent(SplitServiceChanged(bp)),
                galatRentang: alasan.contains(
                  SplitInvalidReason.serviceOutOfRange,
                ),
                warnaTeks: teks,
              ),
              const SizedBox(height: AppSpacing.sm),
              SplitAmountField(
                label: l10n.splitDiscountLabel,
                value: s.discount == 0 ? null : s.discount,
                onChanged: (v) => widget.onEvent(SplitDiscountChanged(v ?? 0)),
              ),
            ],
          ),
        ),
        SplitAmountField(
          label: l10n.splitTotalOnReceipt,
          value: s.totalOverride ?? s.result.helperTotal,
          onChanged: (v) => widget.onEvent(SplitTotalOverrideChanged(v)),
        ),
        if (s.overrideActive)
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.splitOverrideInactive,
                  style: AppTextStyles.bodySmall.copyWith(color: soft),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  // primary di bgDark hanya 3,17:1.
                  foregroundColor: isDark
                      ? AppColors.shoot
                      : AppColors.primaryDeep,
                ),
                onPressed: () =>
                    widget.onEvent(const SplitTotalOverrideChanged(null)),
                child: Text(l10n.splitUseAutoTotal),
              ),
            ],
          ),
        if (s.overrideWarning)
          // Koreksi desain: ikon `caution` + teks `textSoft*` (teks caution 1,94:1).
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 16,
                  color: AppColors.caution,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    l10n.splitOverrideWarning,
                    style: AppTextStyles.bodySmall.copyWith(color: soft),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
