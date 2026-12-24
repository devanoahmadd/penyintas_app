import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_empty_state.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_history_row.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_month_header.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_restore_state.dart';

/// Riwayat Bagi Tagihan, dikelompokkan per bulan kalender (S-D6).
class SplitListPage extends StatelessWidget {
  const SplitListPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warnaSoft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    // Sesudah `go('/split')` (hapus split, E13) Riwayat jadi dasar tumpukan dan
    // Dashboard tak ada lagi di bawahnya. Dibaca dari rute INI, bukan
    // `context.canPop()`: nilai router ikut `true` bila halaman dibangun ulang
    // selagi detail ada di atasnya, lalu basi sesudah detail ditutup.
    final bisaPop = ModalRoute.canPopOf(context) ?? false;
    return PopScope(
      canPop: bisaPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/dashboard');
      },
      child: Scaffold(
        backgroundColor: isDark ? AppColors.bgDark : AppColors.bgLight,
        appBar: AppBar(
          leading: bisaPop
              ? null
              : BackButton(onPressed: () => context.go('/dashboard')),
          title: Text(l10n.splitListTitle, style: AppTextStyles.h2),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push('/split/new'),
          icon: const Icon(Icons.add_rounded),
          label: Text(l10n.splitNew),
        ),
        body: BlocBuilder<SplitListBloc, SplitListState>(
          builder: (context, s) => switch (s.status) {
            SplitListStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            // V12 — layar galat memuat, bukan "belum tersimpan".
            SplitListStatus.failure => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  l10n.splitListLoadFailed,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body.copyWith(color: warnaSoft),
                ),
              ),
            ),
            SplitListStatus.loaded when s.isEmpty => switch (s.restore) {
              SplitRestoreStatus.memuat => const SplitRestoreState(),
              SplitRestoreStatus.gagal => SplitRestoreState(
                onRetry: () => context.read<SplitListBloc>().add(
                  const SplitRestoreRequested(),
                ),
              ),
              SplitRestoreStatus.selesai => const SplitEmptyState(),
            },
            SplitListStatus.loaded => CustomScrollView(
              slivers: [
                for (final g in s.months)
                  SliverMainAxisGroup(
                    slivers: [
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: SplitMonthHeaderDelegate(
                          group: g,
                          summary: s.summaries[g.monthKey],
                          extent: splitMonthHeaderExtent(context),
                        ),
                      ),
                      SliverList.builder(
                        itemCount: g.items.length,
                        itemBuilder: (_, i) =>
                            SplitHistoryRow(header: g.items[i]),
                      ),
                    ],
                  ),
                // Ruang FAB: FAB 56 + margin 16 (= huge + xl) + inset sistem.
                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        AppSpacing.huge +
                        AppSpacing.xl +
                        MediaQuery.viewPaddingOf(context).bottom,
                  ),
                ),
              ],
            ),
          },
        ),
      ),
    );
  }
}
