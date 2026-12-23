import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_name_issue.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_result.dart';

/// Panel B1 (R6): alasan PERTAMA + jumlah sisanya ("· +1 lagi").
String splitInvalidStatusLine({
  required SplitResult result,
  required List<SplitParticipant> participants,
  required AppLocalizations l10n,
}) {
  final alasan = result.invalidReasons;
  final teks = _teks(alasan.first, result, participants, l10n);
  return alasan.length > 1
      ? '$teks · ${l10n.splitInvalidMore(alasan.length - 1)}'
      : teks;
}

String _teks(
  SplitInvalidReason r,
  SplitResult res,
  List<SplitParticipant> orang,
  AppLocalizations l,
) {
  String nama(String id) {
    final p = orang.firstWhere((x) => x.id == id);
    return p.isMe ? l.splitMe : p.name;
  }

  return switch (r) {
    SplitInvalidReason.tooFewPeople => l.splitInvalidTooFewPeople,
    SplitInvalidReason.noSharer => l.splitInvalidNoSharer,
    SplitInvalidReason.duplicateName =>
      res.nameIssues.first.kind == SplitNameIssueKind.sameAsYou
          ? l.splitNameSameAsYou(nama(res.nameIssues.first.participantId))
          : l.splitNameDuplicate(nama(res.nameIssues.first.participantId)),
    SplitInvalidReason.emptyItems => l.splitInvalidEmptyItems,
    SplitInvalidReason.unassignedItem => l.splitInvalidUnassignedItem,
    SplitInvalidReason.sharerWithoutItem => l.splitInvalidSharerWithoutItem(
      nama(res.sharersWithoutItem.first),
    ),
    // V25 — batas dari konstanta yang SAMA dengan validasi; nominal lewat formatRupiah.
    SplitInvalidReason.itemAmountOutOfRange => l.splitInvalidItemAmount(
      formatRupiah(kSplitItemAmountMin),
      formatRupiah(kSplitItemAmountMax),
    ),
    SplitInvalidReason.taxOutOfRange => l.splitInvalidTax,
    SplitInvalidReason.serviceOutOfRange => l.splitInvalidService,
    SplitInvalidReason.discountTooLarge => l.splitInvalidDiscount,
    SplitInvalidReason.subtotalTooLarge => l.splitInvalidSubtotal(
      formatRupiah(kSplitSubtotalMax),
    ),
    SplitInvalidReason.totalNotPositive => l.splitInvalidTotalEmpty,
    SplitInvalidReason.totalBelowSharers => l.splitInvalidTotalBelowSharers(
      orang.where((p) => p.sharing).length,
    ),
    SplitInvalidReason.totalTooLarge => l.splitInvalidTotalLarge(
      formatRupiah(kSplitGrandTotalMax),
    ),
  };
}
