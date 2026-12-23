import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:penyintas_app/core/l10n/app_localizations_ext.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_invalid_reason_text.dart';

/// Panel B1 menempel di bawah editor: bagianmu secara langsung, alasan
/// pertama saat draft belum sah (+ aksi cepat), dan tombol "Lihat hasil".
///
/// Terlipat: pegangan, "Bagianmu" + angka, satu baris ringkas orang lain,
/// tombol. Terbuka: baris ringkas diganti rincian semua penanggung
/// (maks 40% tinggi layar, bisa digulir). Keyboard terbuka: rincian dan baris
/// ringkas disembunyikan.
///
/// Layar pendek (lanskap, keyboard): tinggi panel dibatasi [tinggiTersedia];
/// isinya digulir dan tombol tetap menempel di bawah. Bila tombol saja tak
/// muat, tombol ikut digulir.
class SplitSharePanel extends StatefulWidget {
  const SplitSharePanel({
    super.key,
    required this.state,
    required this.keyboardTerbuka,
    required this.onSave,
    required this.onRemovePerson,
    required this.onStopSharing,
    this.tinggiTersedia = double.infinity,
  });

  final SplitEditorState state;

  /// Dibaca halaman DI ATAS `Scaffold` — Scaffold mengonsumsi `viewInsets`
  /// untuk body-nya, jadi panel sendiri tak bisa melihat keyboard.
  final bool keyboardTerbuka;
  final VoidCallback onSave;
  final ValueChanged<String> onRemovePerson;
  final VoidCallback onStopSharing;

  /// Tinggi area di atas keyboard yang dibagi formulir dan panel.
  final double tinggiTersedia;

  @override
  State<SplitSharePanel> createState() => _SplitSharePanelState();
}

/// Di bawah ini tata letak pendek dipakai (potret biasa jauh di atasnya).
const _kTinggiPendek = 320.0;

/// Sisa minimum untuk formulir (satu baris isian).
const _kSisaFormulir = 48.0;

class _SplitSharePanelState extends State<SplitSharePanel> {
  bool _terbuka = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = widget.state;
    final r = s.result;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final latar = isDark ? AppColors.bgDark : AppColors.primary;
    final teks = isDark ? AppColors.textDark : Colors.white;
    final keyboard = widget.keyboardTerbuka;
    final tanpaAnimasi = MediaQuery.disableAnimationsOf(context);
    final tinggiMaks = MediaQuery.sizeOf(context).height * 0.4;
    final tersedia = widget.tinggiTersedia;
    final pendek = tersedia < _kTinggiPendek;
    final maksPanel = tersedia.isFinite
        ? math.max(tersedia - _kSisaFormulir, tersedia / 2)
        : double.infinity;
    String nama(SplitParticipant p) => p.isMe ? l10n.splitMe : p.name;

    Widget ringkasan() {
      if (!r.isValid) {
        final pertama = r.invalidReasons.first;
        final tanpaItem = pertama == SplitInvalidReason.sharerWithoutItem
            ? s.participants.firstWhere(
                (p) => p.id == r.sharersWithoutItem.first,
              )
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.caution,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  splitInvalidStatusLine(
                    result: r,
                    participants: s.participants,
                    l10n: l10n,
                  ),
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.bgDark,
                  ),
                ),
              ),
            ),
            if (tanpaItem != null)
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: tanpaItem.isMe
                    ? widget.onStopSharing
                    : () => widget.onRemovePerson(tanpaItem.id),
                child: Text(
                  tanpaItem.isMe
                      ? l10n.splitActionStopSharing
                      : l10n.splitActionRemoveFriend(tanpaItem.name),
                  style: AppTextStyles.label.copyWith(color: teks),
                ),
              ),
          ],
        );
      }
      // Persen PPN/Service tak sah: angka di bloc ≠ teks di layar, jadi
      // jangan tampilkan "Bagianmu" yang menyesatkan.
      if (s.percentInputInvalid) {
        return Semantics(
          liveRegion: true,
          child: Container(
            key: const ValueKey('panel-persen-tak-sah'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.caution,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              l10n.splitPercentHint,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.bgDark),
            ),
          ),
        );
      }
      final me = s.me;
      if (!me.sharing) {
        return Text(
          s.payerId == me.id
              ? l10n.splitYouCovered(formatRupiah(r.grandTotal))
              : l10n.splitYouNotSharing,
          style: AppTextStyles.h3.copyWith(color: teks),
        );
      }
      return Semantics(
        label: '${l10n.splitYourShare} ${formatRupiah(r.myShare)}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.splitYourShare,
              style: AppTextStyles.bodySmall.copyWith(color: teks),
            ),
            Text(
              formatRupiah(r.myShare),
              style: AppTextStyles.numericMd.copyWith(color: teks),
            ),
          ],
        ),
      );
    }

    // Orang lain yang menanggung, urut seperti daftar peserta.
    final lain = [
      for (final p in s.participants)
        if (!p.isMe && r.shares.containsKey(p.id)) p,
    ];

    Widget? bawahRingkasan() {
      if (keyboard || !r.isValid || s.percentInputInvalid) return null;
      if (_terbuka) {
        return ConstrainedBox(
          key: const ValueKey('panel-rincian'),
          // Layar pendek: seluruh isi panel sudah digulir, jangan bersarang.
          constraints: BoxConstraints(
            maxHeight: pendek ? double.infinity : tinggiMaks,
          ),
          child: SingleChildScrollView(
            physics: pendek ? const NeverScrollableScrollPhysics() : null,
            child: Column(
              children: [
                for (final p in s.participants.where(
                  (x) => r.shares.containsKey(x.id),
                ))
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 24),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              nama(p),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodySmall.copyWith(
                                color: teks,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            formatRupiah(r.shares[p.id]!),
                            style: AppTextStyles.numericSm.copyWith(
                              color: teks,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
      if (lain.isEmpty) return null;
      return Text(
        [
          for (final p in lain) '${nama(p)} ${formatRupiah(r.shares[p.id]!)}',
        ].join(' · '),
        key: const ValueKey('panel-ringkas-lain'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.bodySmall.copyWith(color: teks),
      );
    }

    final bawah = bawahRingkasan();
    final menyimpan = s.status == SplitEditorStatus.saving;

    final isi = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Area buka/tutup: pegangan + ringkasan (min 48dp), bukan hanya
        // pegangan 24dp.
        Semantics(
          container: true,
          button: true,
          expanded: _terbuka,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _terbuka = !_terbuka),
            // Layar pendek: geser = menggulir isi; ketuk tetap berlaku.
            onVerticalDragEnd: pendek
                ? null
                : (d) =>
                      setState(() => _terbuka = (d.primaryVelocity ?? 0) < 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 24,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: teks,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                      ),
                    ),
                  ),
                  ringkasan(),
                ],
              ),
            ),
          ),
        ),
        // V19 — non-blokir: hasil sah tapi ada bagian 0.
        if (s.zeroShareWarning)
          Container(
            margin: const EdgeInsets.only(top: AppSpacing.sm),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.caution,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              l10n.splitZeroShareWarning(formatRupiah(0)),
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.bgDark),
            ),
          ),
        // Satu-satunya animasi panel: buka/tutup rincian (200 ms easeOut).
        AnimatedSize(
          duration: tanpaAnimasi
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: bawah == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: bawah,
                ),
        ),
      ],
    );
    final tombol = FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        backgroundColor: isDark ? AppColors.shoot : AppColors.surfaceAltLight,
        foregroundColor: isDark ? AppColors.bgDark : AppColors.primaryDeep,
        // Nonaktif eksplisit: bawaan tema tak terbaca di atas panel.
        disabledBackgroundColor: teks.withValues(alpha: 0.08),
        disabledForegroundColor: teks,
      ),
      onPressed: s.canSave ? widget.onSave : null,
      child: menyimpan
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: teks, // spinner bawaan `primary` tak terlihat
              ),
            )
          : Text(l10n.splitSeeResult),
    );

    // Jarak dirapatkan hanya bila panel tak kebagian ruang normal.
    final rapat = maksPanel < 120;
    final atas = rapat ? AppSpacing.xs : AppSpacing.sm;
    final bawahPanel = rapat ? AppSpacing.xs : AppSpacing.lg;
    final jarak = SizedBox(height: rapat ? 0 : AppSpacing.md);
    final tombolMuat =
        maksPanel >=
        atas + bawahPanel + 48 + MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const ValueKey('split-share-panel'),
      constraints: BoxConstraints(maxHeight: maksPanel),
      decoration: BoxDecoration(
        color: latar,
        border: isDark
            ? const Border(top: BorderSide(color: AppColors.shoot))
            : null,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        atas,
        AppSpacing.lg,
        bawahPanel,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: tombolMuat
                    ? isi
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [isi, jarak, tombol],
                      ),
              ),
            ),
            if (tombolMuat) ...[jarak, tombol],
          ],
        ),
      ),
    );
  }
}
