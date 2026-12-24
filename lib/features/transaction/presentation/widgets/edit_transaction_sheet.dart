import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/category_metadata.dart';
import 'package:penyintas_app/features/goal/domain/entities/goal_entity.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/edit_transaction_bloc.dart';

// ── Main Sheet ────────────────────────────────────────────────────────────

class EditTransactionSheet extends StatefulWidget {
  const EditTransactionSheet({
    super.key,
    this.activeGoals = const [],
    this.splitLockTitle,
    this.splitOriginUnopenable = false,
  });
  final List<GoalEntity> activeGoals;

  /// E9 — non-null = transaksi hasil bagi tagihan: nominal, tanggal, dan tipe
  /// read-only (mengikuti split berjudul ini). Hanya kategori & catatan bebas.
  final String? splitLockTitle;

  /// E11 — split asal ada tapi tak bisa dibuka: tetap bisa diedit penuh,
  /// dengan keterangan yang jujur.
  final bool splitOriginUnopenable;

  @override
  State<EditTransactionSheet> createState() => _EditTransactionSheetState();
}

class _EditTransactionSheetState extends State<EditTransactionSheet> {
  final _noteController = TextEditingController();

  bool get _terkunci => widget.splitLockTitle != null;

  @override
  void initState() {
    super.initState();
    // State is seeded in BLoC constructor — safe to read synchronously
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = context.read<EditTransactionBloc>().state;
      if (s is EditTransactionInProgress && s.note.isNotEmpty) {
        _noteController.text = s.note;
      }
      if (!_terkunci) _openNumpad();
    });
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _openNumpad() {
    final bloc = context.read<EditTransactionBloc>();
    final amount = (bloc.state is EditTransactionInProgress)
        ? (bloc.state as EditTransactionInProgress).amount
        : 0;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BlocProvider.value(
        value: bloc,
        child: _EditNumpadSheet(initialAmount: amount),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.bgDark : AppColors.bgLight;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return BlocListener<EditTransactionBloc, EditTransactionState>(
      listener: (context, state) {
        if (state is EditTransactionSuccess) Navigator.of(context).pop(true);
        if (state is EditTransactionError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                state.message,
                style: AppTextStyles.bodySmall.copyWith(color: Colors.white),
              ),
              backgroundColor: AppColors.warn,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: max(screenHeight * 0.88 - viewInsets, 320),
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AppSpacing.sm),
              _EditHandle(isDark: isDark),
              _EditSheetHeader(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Terkunci(
                        terkunci: _terkunci,
                        child: _EditTypeToggle(isDark: isDark),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      GestureDetector(
                        onTap: _terkunci ? null : _openNumpad,
                        child: _EditNominalCard(
                          isDark: isDark,
                          terkunci: _terkunci,
                        ),
                      ),
                      if (_terkunci || widget.splitOriginUnopenable) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _terkunci
                              ? context.l10n.txSplitLockedNote(
                                  widget.splitLockTitle!,
                                )
                              : context.l10n.txSplitOriginUnopenable,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: isDark
                                ? AppColors.textSoftDark
                                : AppColors.textSoftLight,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      _EditSectionLabel(
                        context.l10n.txSectionCategory,
                        isDark: isDark,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _EditCategoryGrid(isDark: isDark),
                      const SizedBox(height: AppSpacing.xl),
                      _EditSectionLabel(
                        context.l10n.txSectionNote,
                        isDark: isDark,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _EditNoteField(
                        controller: _noteController,
                        isDark: isDark,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      _EditSectionLabel(
                        context.l10n.txSectionDate,
                        isDark: isDark,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _Terkunci(
                        terkunci: _terkunci,
                        child: _EditDateField(isDark: isDark),
                      ),
                      if (widget.activeGoals.isNotEmpty)
                        BlocBuilder<EditTransactionBloc, EditTransactionState>(
                          builder: (context, state) {
                            final isIncome =
                                state is EditTransactionInProgress &&
                                state.type == TransactionType.income;
                            if (!isIncome) return const SizedBox.shrink();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: AppSpacing.xl),
                                _EditSectionLabel(
                                  context.l10n.goalLinkLabel,
                                  isDark: isDark,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                _EditGoalPicker(
                                  goals: widget.activeGoals,
                                  isDark: isDark,
                                ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
              _EditSubmitButton(),
              SizedBox(height: AppSpacing.sm + bottomPad),
            ],
          ),
        ),
      ),
    );
  }
}

/// E9 — bagian yang mengikuti split: tak menerima ketukan dan tampak redup.
class _Terkunci extends StatelessWidget {
  const _Terkunci({required this.terkunci, required this.child});
  final bool terkunci;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: terkunci,
    child: Opacity(opacity: terkunci ? 0.5 : 1, child: child),
  );
}

// ── Numpad Sub-Sheet ──────────────────────────────────────────────────────

class _EditNumpadSheet extends StatefulWidget {
  const _EditNumpadSheet({required this.initialAmount});
  final int initialAmount;

  @override
  State<_EditNumpadSheet> createState() => _EditNumpadSheetState();
}

class _EditNumpadSheetState extends State<_EditNumpadSheet> {
  late String _raw;

  @override
  void initState() {
    super.initState();
    _raw = widget.initialAmount == 0 ? '0' : widget.initialAmount.toString();
  }

  void _onDigit(String digit) {
    setState(() {
      if (digit == 'del') {
        _raw = _raw.length <= 1 ? '0' : _raw.substring(0, _raw.length - 1);
      } else if (_raw == '0') {
        _raw = digit == '000' ? '0' : digit;
      } else {
        final next = _raw + digit;
        if (int.tryParse(next) != null && int.parse(next) <= 100000000) {
          _raw = next;
        }
      }
    });
    context.read<EditTransactionBloc>().add(
      EditAmountChanged(int.tryParse(_raw) ?? 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.bgDark : AppColors.bgLight;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final mutedColor = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    final amount = int.tryParse(_raw) ?? 0;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      // Scroll agar numpad tak meluber di layar pendek / teks besar.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpacing.sm),
            _EditHandle(isDark: isDark),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Rp',
                    style: AppTextStyles.numericMd.copyWith(
                      color: mutedColor,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      NumberFormat.decimalPattern('id_ID').format(amount),
                      style: AppTextStyles.numericLg.copyWith(
                        fontSize: 38,
                        color: textColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _EditNumpad(onDigit: _onDigit, isDark: isDark),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  child: Text(
                    context.l10n.txDoneBtn,
                    style: AppTextStyles.label.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ),
            SizedBox(height: AppSpacing.sm + bottomPad),
          ],
        ),
      ),
    );
  }
}

// ── Handle ─────────────────────────────────────────────────────────────────

class _EditHandle extends StatelessWidget {
  const _EditHandle({required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: isDark ? AppColors.borderDark : AppColors.borderLight,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

// ── Sheet Header ───────────────────────────────────────────────────────────

class _EditSheetHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final mutedColor = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    final surfaceColor = isDark
        ? AppColors.surfaceDark
        : AppColors.surfaceLight;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Edit Transaksi',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.h3.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: surfaceColor,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close, size: 16, color: mutedColor),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Section Label ──────────────────────────────────────────────────────────

class _EditSectionLabel extends StatelessWidget {
  const _EditSectionLabel(this.text, {required this.isDark});
  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.label.copyWith(
        fontSize: 13,
        color: isDark ? AppColors.textSoftDark : AppColors.textSoftLight,
      ),
    );
  }
}

// ── Type Toggle ────────────────────────────────────────────────────────────

class _EditTypeToggle extends StatelessWidget {
  const _EditTypeToggle({required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surfaceColor = isDark
        ? AppColors.surfaceDark
        : AppColors.surfaceLight;

    return BlocBuilder<EditTransactionBloc, EditTransactionState>(
      builder: (context, state) {
        final isExpense = state is EditTransactionInProgress
            ? state.type == TransactionType.expense
            : true;

        return Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: _EditTypeButton(
                  label: context.l10n.txIncomeLabel,
                  isActive: !isExpense,
                  activeColor: AppColors.success,
                  isDark: isDark,
                  onTap: () {
                    if (isExpense) {
                      HapticFeedback.selectionClick();
                      context.read<EditTransactionBloc>().add(
                        const EditTypeSet(TransactionType.income),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _EditTypeButton(
                  label: context.l10n.txExpenseLabel,
                  isActive: isExpense,
                  activeColor: AppColors.warn,
                  isDark: isDark,
                  onTap: () {
                    if (!isExpense) {
                      HapticFeedback.selectionClick();
                      context.read<EditTransactionBloc>().add(
                        const EditTypeSet(TransactionType.expense),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EditTypeButton extends StatelessWidget {
  const _EditTypeButton({
    required this.label,
    required this.isActive,
    required this.activeColor,
    required this.isDark,
    required this.onTap,
  });
  final String label;
  final bool isActive;
  final Color activeColor;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final mutedColor = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 44,
        decoration: BoxDecoration(
          color: isActive ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTextStyles.label.copyWith(
            color: isActive ? Colors.white : mutedColor,
          ),
        ),
      ),
    );
  }
}

// ── Nominal Card ───────────────────────────────────────────────────────────

class _EditNominalCard extends StatelessWidget {
  const _EditNominalCard({required this.isDark, this.terkunci = false});
  final bool isDark;

  /// Terkunci (E9): ikon edit disembunyikan — kartu tak menjanjikan aksi mati.
  final bool terkunci;

  @override
  Widget build(BuildContext context) {
    final surfaceColor = isDark ? AppColors.cardDark : AppColors.cardLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final mutedColor = isDark ? AppColors.mutedDark : AppColors.mutedLight;

    return BlocBuilder<EditTransactionBloc, EditTransactionState>(
      builder: (context, state) {
        final amount = state is EditTransactionInProgress ? state.amount : 0;
        final displayStr = NumberFormat.decimalPattern('id_ID').format(amount);

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    context.l10n.txNominalLabel,
                    style: AppTextStyles.caption.copyWith(color: mutedColor),
                  ),
                  const Spacer(),
                  if (!terkunci)
                    Icon(Icons.edit_outlined, size: 14, color: mutedColor),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Rp',
                    style: AppTextStyles.numericMd.copyWith(
                      color: mutedColor,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      displayStr,
                      style: AppTextStyles.numericLg.copyWith(
                        fontSize: 38,
                        color: amount == 0 ? mutedColor : textColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Category Grid ──────────────────────────────────────────────────────────

class _EditCategoryGrid extends StatelessWidget {
  const _EditCategoryGrid({required this.isDark});
  final bool isDark;

  static const _cats = [
    'food',
    'transport',
    'shopping',
    'health',
    'internet',
    'fixed',
    'other',
  ];

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<EditTransactionBloc, EditTransactionState>(
      builder: (context, state) {
        final selected = state is EditTransactionInProgress
            ? state.category
            : 'food';

        return GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: _cats
              .map(
                (cat) => _EditCategoryCell(
                  category: cat,
                  isSelected: cat == selected,
                  isDark: isDark,
                  onTap: () => context.read<EditTransactionBloc>().add(
                    EditCategorySelected(cat),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _EditCategoryCell extends StatelessWidget {
  const _EditCategoryCell({
    required this.category,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });
  final String category;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final surfaceColor = isDark ? AppColors.cardDark : AppColors.cardLight;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final (icon, _) = CategoryMetadata.of(category);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : surfaceColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primary : borderColor,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: isSelected ? Colors.white : textColor),
            const SizedBox(height: 4),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: _CategoryLabel(
                  CategoryMetadata.resolveLabelFromSlug(
                    category,
                    context.l10n,
                  ).toUpperCase(),
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10,
                    color: isSelected ? Colors.white : textColor,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Label sel kategori: maksimal dua baris dan tak pernah patah di tengah kata.
/// Bila kata terpanjang melebihi sel (layar 320dp, skala teks besar), seluruh
/// label diperkecil, bukan dipotong.
class _CategoryLabel extends StatelessWidget {
  const _CategoryLabel(this.label, {required this.style});
  final String label;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final longestWord = painter.minIntrinsicWidth.ceilToDouble();
        painter.dispose();
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: max(longestWord, constraints.maxWidth),
            child: Text(
              label,
              style: style,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    );
  }
}

// ── Note Field ─────────────────────────────────────────────────────────────

class _EditNoteField extends StatelessWidget {
  const _EditNoteField({required this.controller, required this.isDark});
  final TextEditingController controller;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surfaceColor = isDark ? AppColors.cardDark : AppColors.cardLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final mutedColor = isDark ? AppColors.mutedDark : AppColors.mutedLight;

    return TextField(
      controller: controller,
      style: AppTextStyles.bodySmall.copyWith(color: textColor),
      maxLines: 1,
      maxLength: 100,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        hintText: context.l10n.txNoteHint,
        hintStyle: AppTextStyles.bodySmall.copyWith(color: mutedColor),
        filled: true,
        fillColor: surfaceColor,
        counterText: '',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.primary),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
      ),
      onChanged: (v) =>
          context.read<EditTransactionBloc>().add(EditNoteChanged(v)),
    );
  }
}

// ── Date Field ─────────────────────────────────────────────────────────────

class _EditDateField extends StatelessWidget {
  const _EditDateField({required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<EditTransactionBloc, EditTransactionState>(
      builder: (context, state) {
        final date = state is EditTransactionInProgress
            ? state.date
            : DateTime.now();
        final label =
            '${DateFormat('d MMM yyyy', 'id_ID').format(date)} · ${DateFormat('HH:mm').format(date)}';
        final surfaceColor = isDark ? AppColors.cardDark : AppColors.cardLight;
        final borderColor = isDark
            ? AppColors.borderDark
            : AppColors.borderLight;
        final textColor = isDark ? AppColors.textDark : AppColors.textLight;
        final mutedColor = isDark ? AppColors.mutedDark : AppColors.mutedLight;

        return GestureDetector(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date,
              firstDate: DateTime.now().subtract(const Duration(days: 365)),
              lastDate: DateTime.now(),
              builder: (ctx, child) => Theme(
                data: Theme.of(ctx).copyWith(
                  colorScheme: ColorScheme.fromSeed(
                    seedColor: AppColors.primary,
                    brightness: Theme.of(ctx).brightness,
                  ),
                ),
                child: child!,
              ),
            );
            if (picked == null || !context.mounted) return;
            final time = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.fromDateTime(date),
            );
            if (!context.mounted) return;
            context.read<EditTransactionBloc>().add(
              EditDateChanged(
                DateTime(
                  picked.year,
                  picked.month,
                  picked.day,
                  time?.hour ?? date.hour,
                  time?.minute ?? date.minute,
                ),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: 18,
                  color: mutedColor,
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    label,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: textColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ── Numpad ─────────────────────────────────────────────────────────────────

class _EditNumpad extends StatelessWidget {
  const _EditNumpad({required this.onDigit, required this.isDark});
  final void Function(String) onDigit;
  final bool isDark;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['000', '0', 'del'],
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Column(
        children: _rows
            .map(
              (row) => Row(
                children: row
                    .map(
                      (key) => Expanded(
                        child: _EditNumpadKey(
                          label: key,
                          onTap: () => onDigit(key),
                          isDark: isDark,
                        ),
                      ),
                    )
                    .toList(),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _EditNumpadKey extends StatelessWidget {
  const _EditNumpadKey({
    required this.label,
    required this.onTap,
    required this.isDark,
  });
  final String label;
  final VoidCallback onTap;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        alignment: Alignment.center,
        child: label == 'del'
            ? Icon(Icons.backspace_outlined, size: 20, color: textColor)
            : Text(
                label,
                style: AppTextStyles.h3.copyWith(
                  fontSize: 18,
                  color: textColor,
                ),
              ),
      ),
    );
  }
}

// ── Goal Picker ────────────────────────────────────────────────────────────

class _EditGoalPicker extends StatelessWidget {
  const _EditGoalPicker({required this.goals, required this.isDark});
  final List<GoalEntity> goals;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surfaceColor = isDark ? AppColors.cardDark : AppColors.cardLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final mutedColor = isDark ? AppColors.mutedDark : AppColors.mutedLight;

    return BlocBuilder<EditTransactionBloc, EditTransactionState>(
      builder: (context, state) {
        final selectedId = state is EditTransactionInProgress
            ? state.selectedGoalId
            : null;

        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: selectedId != null ? AppColors.primary : borderColor,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int?>(
              value: selectedId,
              isExpanded: true,
              dropdownColor: surfaceColor,
              style: AppTextStyles.body.copyWith(color: textColor),
              icon: Icon(Icons.expand_more, color: mutedColor),
              hint: Text(
                context.l10n.goalLinkNone,
                style: AppTextStyles.body.copyWith(color: mutedColor),
              ),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(
                    context.l10n.goalLinkNone,
                    style: AppTextStyles.body.copyWith(color: mutedColor),
                  ),
                ),
                ...goals.map(
                  (g) => DropdownMenuItem<int?>(
                    value: g.id,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.flag_outlined,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            g.title,
                            style: AppTextStyles.body.copyWith(
                              color: textColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              onChanged: (id) =>
                  context.read<EditTransactionBloc>().add(EditGoalSelected(id)),
            ),
          ),
        );
      },
    );
  }
}

// ── Submit Button ──────────────────────────────────────────────────────────

class _EditSubmitButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<EditTransactionBloc, EditTransactionState>(
      builder: (context, state) {
        final isLoading = state is EditTransactionLoading;
        final isValid = state is EditTransactionInProgress && state.isValid;

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            0,
          ),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: isValid && !isLoading
                  ? () => context.read<EditTransactionBloc>().add(
                      const SubmitEdit(),
                    )
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primary.withValues(
                  alpha: 0.4,
                ),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      'Simpan Perubahan',
                      style: AppTextStyles.label.copyWith(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}
