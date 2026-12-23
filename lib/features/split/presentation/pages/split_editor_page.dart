import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/di/injection_container.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_name_suggestions.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_date_range.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_text_input_formatter.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_amount_field.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_fees_block.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_item_row.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_item_sheet.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_name_sheet.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_participant_chips.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_share_panel.dart';

/// Editor Bagi Tagihan (baru & ubah). Panel B1 menempel di bawah.
class SplitEditorPage extends StatefulWidget {
  const SplitEditorPage({super.key, this.loadSuggestions});

  /// Injeksi test; default `sl<GetNameSuggestions>()`.
  final Future<List<String>> Function(Set<String> takenKeys)? loadSuggestions;

  @override
  State<SplitEditorPage> createState() => _SplitEditorPageState();
}

class _SplitEditorPageState extends State<SplitEditorPage> {
  /// Penjaga SEKALI-PAKAI (kelas bug pop ganda, memori proyek): emisi
  /// `saved`/`notFound` susulan tak boleh menavigasi dua kali.
  bool _sudahNavigasi = false;

  /// `context.read` dijalankan saat callback dipanggil — BUKAN di `build()`
  /// (pola widget kanonik proyek).
  void _kirim(SplitEditorEvent e) => context.read<SplitEditorBloc>().add(e);

  Future<List<String>> _saran(Set<String> taken) async {
    final f = widget.loadSuggestions;
    if (f != null) return f(taken);
    final r = await sl<GetNameSuggestions>()(taken);
    return r.getOrElse(() => const []);
  }

  Future<void> _tambahNama(SplitEditorState s) async {
    final bloc = context.read<SplitEditorBloc>();
    final taken = {
      for (final p in s.participants)
        if (!p.isMe) nameKey(p.name),
    };
    final nama = await showSplitNameSheet(
      context,
      suggestions: _saran(taken),
      takenKeys: taken,
      selfKeys: SplitCalculator.selfNameKeysFor(s.meName),
    );
    if (nama != null && mounted) bloc.add(SplitPersonAdded(nama));
  }

  Future<void> _ubahItem([SplitItem? awal]) async {
    final bloc = context.read<SplitEditorBloc>();
    final h = await showSplitItemSheet(context, initial: awal);
    if (h == null) return;
    if (awal == null) {
      bloc.add(SplitItemAdded(h.name, h.amount));
    } else if (h.delete) {
      bloc.add(SplitItemRemoved(awal.id));
    } else {
      bloc.add(SplitItemUpdated(awal.id, h.name, h.amount));
    }
  }

  Future<bool> _konfirmasiBuang() async {
    final l10n = context.l10n;
    final ya = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.splitDiscardTitle),
        content: Text(l10n.splitDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.btnCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.splitDiscardConfirm),
          ),
        ],
      ),
    );
    return ya ?? false;
  }

  Future<void> _dialogE8(SplitEditorState s) async {
    final l10n = context.l10n;
    final bloc = context.read<SplitEditorBloc>();
    final hapus = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        content: Text(
          l10n.splitE8Body(formatRupiah(0), formatRupiah(s.confirmAmount ?? 0)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.splitE8Cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.splitE8Delete),
          ),
        ],
      ),
    );
    bloc.add(
      hapus == true
          ? const SplitDeleteRecordConfirmed()
          : const SplitDeleteRecordCancelled(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Dibaca di atas Scaffold (Scaffold mengonsumsi viewInsets untuk body).
    final keyboardTerbuka = MediaQuery.viewInsetsOf(context).bottom > 0;
    return MultiBlocListener(
      listeners: [
        BlocListener<SplitEditorBloc, SplitEditorState>(
          listenWhen: (p, c) =>
              p.status != SplitEditorStatus.saved &&
              c.status == SplitEditorStatus.saved,
          listener: (context, s) {
            if (_sudahNavigasi) return;
            _sudahNavigasi = true;
            // S-D1 — baru: ganti editor dengan detail (back → Riwayat); edit: pop.
            if (s.isEdit) {
              context.pop();
            } else {
              context.pushReplacement('/split/${s.splitId}');
            }
          },
        ),
        BlocListener<SplitEditorBloc, SplitEditorState>(
          listenWhen: (p, c) =>
              p.status != SplitEditorStatus.notFound &&
              c.status == SplitEditorStatus.notFound,
          listener: (context, s) {
            if (_sudahNavigasi) return;
            _sudahNavigasi = true;
            // Messenger ROOT, hidup lintas rute.
            final messenger = ScaffoldMessenger.of(context);
            context.go('/split');
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  s.failure == null ? l10n.splitNotFound : l10n.splitLoadFailed,
                ),
              ),
            );
          },
        ),
        BlocListener<SplitEditorBloc, SplitEditorState>(
          listenWhen: (p, c) =>
              p.status != SplitEditorStatus.confirmDeleteRecord &&
              c.status == SplitEditorStatus.confirmDeleteRecord,
          listener: (context, s) => _dialogE8(s),
        ),
        BlocListener<SplitEditorBloc, SplitEditorState>(
          // `notFound` + failure = gagal MEMBUKA; pesannya di listener di atas.
          listenWhen: (p, c) =>
              c.status != SplitEditorStatus.notFound &&
              p.failure != c.failure &&
              c.failure != null,
          listener: (context, s) => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.failure is NotSignedInFailure
                    ? l10n.splitSessionExpired
                    : l10n.splitSaveFailed,
              ),
            ),
          ),
        ),
      ],
      child: BlocBuilder<SplitEditorBloc, SplitEditorState>(
        builder: (context, s) {
          return PopScope(
            canPop: !s.dirty && s.status != SplitEditorStatus.saving,
            onPopInvokedWithResult: (didPop, _) async {
              // Review Focus #2 — saat menyimpan, back sistem diabaikan.
              if (didPop || s.status == SplitEditorStatus.saving) return;
              if (await _konfirmasiBuang() && context.mounted) context.pop();
            },
            child: Scaffold(
              backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
              appBar: AppBar(
                title: Text(
                  s.isEdit
                      ? l10n.splitEditorTitleEdit
                      : l10n.splitEditorTitleNew,
                ),
              ),
              body: s.status == SplitEditorStatus.loading
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(
                      builder: (context, ruang) => Column(
                        children: [
                          Expanded(
                            // V10 — form beku saat menyimpan / dialog E8.
                            child: AbsorbPointer(
                              absorbing:
                                  s.status == SplitEditorStatus.saving ||
                                  s.status ==
                                      SplitEditorStatus.confirmDeleteRecord,
                              child: ListView(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                children: [
                                  SegmentedButton<SplitMode>(
                                    segments: [
                                      ButtonSegment(
                                        value: SplitMode.equal,
                                        label: Text(l10n.splitModeEqual),
                                      ),
                                      ButtonSegment(
                                        value: SplitMode.itemized,
                                        label: Text(l10n.splitModeItemized),
                                      ),
                                    ],
                                    selected: {s.mode},
                                    onSelectionChanged: (v) =>
                                        _kirim(SplitModeChanged(v.single)),
                                  ),
                                  const SizedBox(height: AppSpacing.lg),
                                  SplitParticipantChips(
                                    participants: s.participants,
                                    onToggleMe: () =>
                                        _kirim(const SplitMeSharingToggled()),
                                    onRemove: (id) =>
                                        _kirim(SplitPersonRemoved(id)),
                                    onAdd: () => _tambahNama(s),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  _BarisPembayar(
                                    state: s,
                                    onPick: (id) =>
                                        _kirim(SplitPayerChanged(id)),
                                  ),
                                  const SizedBox(height: AppSpacing.xl),
                                  if (s.mode == SplitMode.equal)
                                    SplitAmountField(
                                      label: l10n.splitTotalOnReceipt,
                                      value: s.equalTotal,
                                      onChanged: (v) =>
                                          _kirim(SplitEqualTotalChanged(v)),
                                    )
                                  else ...[
                                    for (final it in s.items)
                                      SplitItemRow(
                                        item: it,
                                        sharers: s.participants
                                            .where((p) => p.sharing)
                                            .toList(),
                                        onToggle: (pid) => _kirim(
                                          SplitItemAssigneeToggled(it.id, pid),
                                        ),
                                        onEdit: () => _ubahItem(it),
                                      ),
                                    if (s.items.length < kSplitMaxItems)
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(48, 48),
                                          // primary di bgDark hanya 3,17:1.
                                          foregroundColor: isDark
                                              ? AppColors.shoot
                                              : AppColors.primaryDeep,
                                        ),
                                        onPressed: () => _ubahItem(),
                                        icon: const Icon(Icons.add_rounded),
                                        label: Text(l10n.splitAddItem),
                                      )
                                    else
                                      Text(
                                        l10n.splitLimitItems(kSplitMaxItems),
                                        style: AppTextStyles.caption,
                                      ), // V25
                                    // Key tetap: indeks bergeser saat item bertambah,
                                    // state (teks galat) tak boleh dibuat ulang.
                                    SplitFeesBlock(
                                      key: const ValueKey('split-fees-block'),
                                      state: s,
                                      onEvent: _kirim,
                                    ),
                                  ],
                                  const SizedBox(height: AppSpacing.xl),
                                  _BlokJudulTanggal(
                                    state: s,
                                    onTitle: (v) =>
                                        _kirim(SplitTitleChanged(v)),
                                    onDate: (k) => _kirim(SplitDateChanged(k)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SplitSharePanel(
                            state: s,
                            keyboardTerbuka: keyboardTerbuka,
                            tinggiTersedia: ruang.maxHeight,
                            onSave: () => _kirim(const SplitSaveRequested()),
                            onRemovePerson: (id) =>
                                _kirim(SplitPersonRemoved(id)),
                            onStopSharing: () =>
                                _kirim(const SplitMeSharingToggled()),
                          ),
                        ],
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

/// Baris "Dibayar oleh …" → bottom sheet pilih pembayar.
class _BarisPembayar extends StatelessWidget {
  const _BarisPembayar({required this.state, required this.onPick});

  final SplitEditorState state;
  final ValueChanged<String> onPick;

  Future<void> _buka(BuildContext context) async {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String nama(SplitParticipant p) => p.isMe ? l10n.splitMe : p.name;
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (c) => Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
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
                Text(l10n.splitPayerSheetTitle, style: AppTextStyles.h3),
                const SizedBox(height: AppSpacing.sm),
                RadioGroup<String>(
                  groupValue: state.payerId,
                  onChanged: (v) => Navigator.of(c).pop(v),
                  child: Column(
                    children: [
                      for (final p in state.participants)
                        RadioListTile<String>(
                          value: p.id,
                          title: Text(
                            nama(p),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (id != null) onPick(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final soft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final pembayar = state.participants.firstWhere(
      (p) => p.id == state.payerId,
      orElse: () => state.me,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: () => _buka(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.splitPayerRow(
                  pembayar.isMe ? l10n.splitMe : pembayar.name,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(color: soft),
              ),
            ),
            Icon(Icons.expand_more, color: soft),
          ],
        ),
      ),
    );
  }
}

/// Blok judul & tanggal. V9 — controller judul diisi SEKALI dari state
/// (mode Edit), tak disinkronkan ulang tiap rebuild.
class _BlokJudulTanggal extends StatefulWidget {
  const _BlokJudulTanggal({
    required this.state,
    required this.onTitle,
    required this.onDate,
  });

  final SplitEditorState state;
  final ValueChanged<String> onTitle;
  final ValueChanged<int> onDate;

  @override
  State<_BlokJudulTanggal> createState() => _BlokJudulTanggalState();
}

class _BlokJudulTanggalState extends State<_BlokJudulTanggal> {
  late final TextEditingController _judul = TextEditingController(
    text: widget.state.title,
  );

  @override
  void dispose() {
    _judul.dispose();
    super.dispose();
  }

  Future<void> _pilihTanggal() async {
    final s = widget.state;
    final k = await pickSplitDate(
      context,
      currentDayKey: s.dayKey,
      todayKey: s.todayKey,
    );
    if (k != null) widget.onDate(k);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = widget.state;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final teks = isDark ? AppColors.textDark : AppColors.textLight;
    final soft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final locale = Localizations.localeOf(context).toString();
    final pindahCatatan =
        s.isRecorded &&
        s.originalDayKey != null &&
        s.dayKey != s.originalDayKey;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _judul,
          maxLines: 1,
          textInputAction: TextInputAction.done,
          inputFormatters: const [SplitTextInputFormatter()], // V7
          decoration: InputDecoration(
            labelText: l10n.splitTitleLabel,
            errorText: s.titleTooLong ? l10n.splitTextTooLong : null,
            // warn di surface hanya 2,31:1 → teks galat pakai text*.
            errorStyle: AppTextStyles.caption.copyWith(color: teks),
            errorMaxLines: 3,
          ),
          onChanged: widget.onTitle,
        ),
        const SizedBox(height: AppSpacing.md),
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: _pilihTanggal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.splitDateLabel,
                    style: AppTextStyles.body.copyWith(color: soft),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Flexible(
                  child: Text(
                    DateFormat(
                      'EEEE, d MMM y',
                      locale,
                    ).format(localMidnightOf(s.dayKey)),
                    textAlign: TextAlign.end,
                    style: AppTextStyles.body.copyWith(color: teks),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (pindahCatatan)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              l10n.splitDateMovesRecord,
              style: AppTextStyles.bodySmall.copyWith(color: soft),
            ),
          ),
      ],
    );
  }
}
