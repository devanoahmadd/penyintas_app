import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// Chip peserta (§4.3 butir 2). Chip "Aku" = sakelar "ikut menanggung"
/// (R5), berlabel `splitMe` — `displayName` hanya untuk teks share/PNG.
class SplitParticipantChips extends StatelessWidget {
  const SplitParticipantChips({
    super.key,
    required this.participants,
    required this.onToggleMe,
    required this.onRemove,
    required this.onAdd,
  });

  final List<SplitParticipant> participants;
  final VoidCallback onToggleMe;
  final ValueChanged<String> onRemove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final me = participants.firstWhere((p) => p.isMe);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        Tooltip(
          message: l10n.splitMeSharing,
          child: FilterChip(
            label: Text(l10n.splitMe),
            selected: me.sharing,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            onSelected: (_) => onToggleMe(),
          ),
        ),
        for (final p in participants.where((x) => !x.isMe))
          InputChip(
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            deleteButtonTooltipMessage: l10n.splitActionRemoveFriend(p.name),
            onDeleted: () => onRemove(p.id),
          ),
        if (participants.length < kSplitMaxPeople)
          ActionChip(
            avatar: Icon(
              Icons.add_rounded,
              size: 18,
              // primary di chip gelap hanya 2,6:1; sama dengan "Tambah item".
              color: isDark ? AppColors.shoot : null,
            ),
            label: Text(l10n.splitAddPerson),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            onPressed: onAdd,
          )
        else
          Text(
            l10n.splitLimitPeople(kSplitMaxPeople),
            style: AppTextStyles.caption,
          ), // V25
      ],
    );
  }
}
