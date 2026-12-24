import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/di/injection_container.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/core/utils/category_metadata.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/services/split_display_title.dart';
import 'package:penyintas_app/features/split/domain/usecases/undo_delete_split.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_detail_bloc.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_receipt_view.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_record_sheet.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_share_sheet.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/edit_transaction_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/edit_transaction_sheet.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

/// Detail satu split (§4.4): bagianmu, rincian bergaya struk, status tercatat,
/// serta hapus/Urungkan. Bloc disediakan rute (N1).
class SplitDetailPage extends StatefulWidget {
  const SplitDetailPage({super.key, required this.splitId});
  final String splitId;

  @override
  State<SplitDetailPage> createState() => _SplitDetailPageState();
}

class _SplitDetailPageState extends State<SplitDetailPage> {
  /// SATU penjaga untuk `deleted` DAN `missing` (P4): hapus-sendiri yang
  /// disusul `missing` dari stream tak boleh memunculkan pesan kedua.
  bool _sudahNavigasi = false;

  void _keluar(String pesan, {DeletedSplitSnapshot? snap}) {
    if (_sudahNavigasi) return;
    _sudahNavigasi = true;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context); // ROOT — hidup lintas rute
    final undo = sl<UndoDeleteSplit>(); // tanpa state (P4)
    context.go('/split');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(pesan),
          // WAJIB eksplisit: kehadiran `action` diam-diam membatalkan duration.
          persist: false,
          action: snap == null
              ? null
              : SnackBarAction(
                  label: l10n.splitUndo,
                  onPressed: () async {
                    // V13 — hasil Urungkan tak pernah diabaikan; SessionChanged = diam.
                    final r = await undo(snap);
                    r.fold((f) {
                      if (f is! SessionChangedFailure) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(l10n.splitUndoFailed)),
                        );
                      }
                    }, (_) {});
                  },
                ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MultiBlocListener(
      listeners: [
        BlocListener<SplitDetailBloc, SplitDetailState>(
          listenWhen: (p, c) =>
              p.status != SplitDetailStatus.deleted &&
              c.status == SplitDetailStatus.deleted,
          // V2 — split tak-bisa-dibuka: tanpa Urungkan (writer juga menolaknya).
          listener: (context, s) => _keluar(
            l10n.splitDeleted,
            snap: s.header?.payloadState == SplitPayloadState.ok
                ? s.deleted
                : null,
          ),
        ),
        BlocListener<SplitDetailBloc, SplitDetailState>(
          listenWhen: (p, c) =>
              p.status != SplitDetailStatus.missing &&
              c.status == SplitDetailStatus.missing,
          listener: (context, s) => _keluar(l10n.splitNotFound),
        ),
        BlocListener<SplitDetailBloc, SplitDetailState>(
          listenWhen: (p, c) =>
              p.recordSeq != c.recordSeq &&
              c.lastRecord != RecordShareOutcome.nothingToRecord,
          listener: (context, s) => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.lastRecord == RecordShareOutcome.recorded
                    ? l10n.splitRecordedDone
                    : l10n.splitAlreadyRecorded,
              ),
            ),
          ),
        ),
        BlocListener<SplitDetailBloc, SplitDetailState>(
          listenWhen: (p, c) => p.failure != c.failure && c.failure != null,
          listener: (context, s) => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(switch (s.failure) {
                NotSignedInFailure() => l10n.splitSessionExpired,
                _ when s.failedAction == SplitDetailAction.delete =>
                  l10n.splitDeleteFailed,
                _ => l10n.splitSaveFailed,
              }),
            ),
          ),
        ),
      ],
      child: BlocBuilder<SplitDetailBloc, SplitDetailState>(
        builder: (context, s) => _Isi(state: s),
      ),
    );
  }
}

class _Isi extends StatelessWidget {
  const _Isi({required this.state});
  final SplitDetailState state;

  bool get _takBisaDibuka =>
      state.status == SplitDetailStatus.unopenable ||
      (state.record == null &&
          state.header != null &&
          state.header!.payloadState != SplitPayloadState.ok);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final header = state.header;
    final judul = header == null
        ? l10n.splitDetailTitle
        : splitDisplayTitle(
            title: header.title,
            dayKey: header.dayKey,
            s: L10nSplitShareStrings(l10n),
          );
    final adaMenu =
        header != null &&
        (state.status == SplitDetailStatus.loaded ||
            state.status == SplitDetailStatus.unopenable ||
            state.status == SplitDetailStatus.deleting);
    return Scaffold(
      backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
      appBar: AppBar(
        title: Text(judul, style: AppTextStyles.h2),
        actions: [
          if (state.status == SplitDetailStatus.loaded && state.record != null)
            IconButton(
              tooltip: l10n.splitShare,
              icon: const Icon(Icons.ios_share),
              onPressed: () => showSplitShareSheet(
                context,
                record: state.record!,
                onShared: (f) => catatTelemetri(
                  () => sl<AnalyticsService>().logSplitShared(format: f.name),
                ),
              ),
            ),
          if (adaMenu)
            PopupMenuButton<String>(
              onSelected: (v) => _pilihMenu(context, v),
              itemBuilder: (_) => [
                PopupMenuItem<String>(
                  value: 'edit',
                  enabled: state.status == SplitDetailStatus.loaded,
                  child: Text(l10n.splitMenuEdit),
                ),
                PopupMenuItem<String>(
                  value: 'delete',
                  enabled: state.status != SplitDetailStatus.deleting,
                  child: Text(l10n.splitMenuDelete),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(child: _badan(context, l10n, isDark)),
    );
  }

  Widget _badan(BuildContext context, AppLocalizations l10n, bool isDark) {
    if (state.status == SplitDetailStatus.loadFailed) {
      // Galat muat ≠ split rusak: hanya pesan, tanpa aksi apa pun.
      return _Pesan(teks: l10n.splitLoadFailed);
    }
    if (_takBisaDibuka) {
      return _Pesan(
        teks: state.header?.payloadState == SplitPayloadState.newerVersion
            ? l10n.splitUnopenableNewer
            : l10n.splitUnopenableCorrupt,
      );
    }
    final record = state.record;
    final header = state.header;
    if (record == null || header == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _Terbuka(state: state, header: header, record: record);
  }

  Future<void> _pilihMenu(BuildContext context, String pilihan) async {
    final bloc = context.read<SplitDetailBloc>();
    if (pilihan == 'edit') {
      context.push('/split/${state.header!.id}/edit');
      return;
    }
    final hasil = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _DialogHapus(tx: state.linkedTx, permanen: _takBisaDibuka),
    );
    if (hasil != null) bloc.add(SplitDeleteRequested(alsoDeleteTx: hasil));
  }
}

/// Pesan tengah-layar (galat muat / tak bisa dibuka) — teks `textSoft*`
/// (kontras ≥ 4,5 di `bg*`).
class _Pesan extends StatelessWidget {
  const _Pesan({required this.teks});
  final String teks;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          teks,
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(
            color: isDark ? AppColors.textSoftDark : AppColors.textSoftLight,
          ),
        ),
      ),
    );
  }
}

class _Terbuka extends StatelessWidget {
  const _Terbuka({
    required this.state,
    required this.header,
    required this.record,
  });
  final SplitDetailState state;
  final SplitHeader header;
  final SplitRecord record;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final textSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    final tx = state.linkedTx;
    final sheetAksi = isDark ? AppColors.shoot : AppColors.primaryDeep;
    final tanpaBagian = header.myShare == 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DateFormat(
              'EEEE, d MMM y',
              l10n.locale.languageCode,
            ).format(localMidnightOf(header.dayKey)),
            style: AppTextStyles.bodySmall.copyWith(color: textSoft),
          ),
          const SizedBox(height: AppSpacing.md),
          // Hero langsung di atas latar (catatan desain).
          if (tanpaBagian)
            Text(
              header.paidByMe
                  ? l10n.splitYouCovered(formatRupiah(header.total))
                  : l10n.splitYouNotSharing,
              style: AppTextStyles.h3.copyWith(color: textColor),
            )
          else ...[
            Text(
              l10n.splitYourShare,
              style: AppTextStyles.bodySmall.copyWith(color: textSoft),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              formatRupiah(header.myShare),
              style: AppTextStyles.numericLg.copyWith(color: textColor),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          SplitReceiptView(record: record),
          if (header.paidByMe) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.splitPaidByMeNote(
                formatRupiah(header.total - header.myShare),
              ),
              style: AppTextStyles.bodySmall.copyWith(color: textSoft),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          if (tx != null)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: sheetAksi,
                minimumSize: const Size(48, 48),
                alignment: Alignment.centerLeft,
              ),
              onPressed: () => _bukaTransaksi(context, tx),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(
                l10n.splitRecordedRow(
                  CategoryMetadata.resolveLabelFromSlug(tx.category, l10n),
                ),
                style: AppTextStyles.body,
              ),
            )
          else if (header.myShare > 0)
            PrimaryButton(
              label: l10n.splitRecordMyShare,
              onPressed: () => _catat(context),
            ),
        ],
      ),
    );
  }

  Future<void> _catat(BuildContext context) async {
    final bloc = context.read<SplitDetailBloc>();
    final slug = await showSplitRecordSheet(
      context,
      categories: state.expenseCategories,
      initialCategory: state.defaultCategory,
      dayKey: header.dayKey,
      amount: header.myShare,
    );
    if (slug != null) bloc.add(SplitRecordRequested(slug));
  }

  Future<void> _bukaTransaksi(
    BuildContext context,
    TransactionEntity tx,
  ) => showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    // P5 — EditTransactionBloc tak terdaftar di DI; dibangun langsung
    // (pola `transaction_list_page._openEditSheet`). Tanpa TransactionListBloc.
    builder: (_) => BlocProvider(
      create: (_) => EditTransactionBloc(
        updateTransaction: sl<UpdateTransactionUseCase>(),
        initial: tx,
        nominalTerkunci: true,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        // E9 — split sendiri selalu bisa dibuka di halaman ini: kunci
        // nominal/tanggal/tipe memakai judul tampilannya.
        child: EditTransactionSheet(
          activeGoals: const [],
          splitLockTitle: splitDisplayTitle(
            title: header.title,
            dayKey: header.dayKey,
            s: L10nSplitShareStrings(context.l10n),
          ),
        ),
      ),
    ),
  );
}

/// Dialog hapus (E17). Hasil: `alsoDeleteTx`, atau null bila dibatalkan.
class _DialogHapus extends StatefulWidget {
  const _DialogHapus({required this.tx, required this.permanen});
  final TransactionEntity? tx;

  /// V2 — split tak-bisa-dibuka: hapus permanen, tanpa Urungkan.
  final bool permanen;

  @override
  State<_DialogHapus> createState() => _DialogHapusState();
}

class _DialogHapusState extends State<_DialogHapus> {
  bool _hapusJuga = false; // default TIDAK

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textDark : AppColors.textLight;
    final tx = widget.tx;
    return AlertDialog(
      title: Text(l10n.splitDeleteTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.permanen)
              Text(
                l10n.splitDeletePermanent,
                style: AppTextStyles.body.copyWith(color: textColor),
              ),
            if (tx != null)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _hapusJuga,
                onChanged: (v) => setState(() => _hapusJuga = v ?? false),
                title: Text(
                  l10n.splitDeleteAlsoRecord(formatRupiah(tx.amount)),
                  style: AppTextStyles.body.copyWith(color: textColor),
                ),
              ),
          ],
        ),
      ),
      actions: [
        // V8 — teks `warn` di latar dialog gagal 4,5:1: teks netral + ikon warn.
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: textColor,
            minimumSize: const Size(48, 48),
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.btnCancel),
        ),
        TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: textColor,
            minimumSize: const Size(48, 48),
          ),
          onPressed: () => Navigator.of(context).pop(_hapusJuga),
          icon: const Icon(Icons.delete_outline, color: AppColors.warn),
          label: Text(l10n.splitMenuDelete),
        ),
      ],
    );
  }
}
