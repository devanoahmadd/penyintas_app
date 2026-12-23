import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/services/split_display_title.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_strings.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

class SplitTxLink {
  const SplitTxLink({this.lockTitle, this.originUnopenable = false});

  /// Non-null = nominal, tanggal, tipe milik split (E9).
  final String? lockTitle;

  /// E11 — split asal ada tapi tak bisa dibuka: transaksi tetap bisa diedit.
  final bool originUnopenable;
}

/// P9 — keterangan teks biasa, BUKAN tautan navigasi (TransactionListBloc
/// tak reaktif; navigasi bolak-balik meninggalkan daftar basi).
Future<SplitTxLink> resolveSplitTxLink({
  required TransactionEntity tx,
  required WatchSplit watchSplit,
  required SplitShareStrings strings,
}) async {
  final id = tx.sourceSplitId ?? tx.id.substring(kSplitTxIdPrefix.length);
  final muat = await watchSplit(id).first;
  return muat.fold(
    (_) => const SplitTxLink(),
    (l) => switch (l) {
      SplitLoaded(:final record) => SplitTxLink(
        lockTitle: splitDisplayTitle(
          title: record.header.title,
          dayKey: record.header.dayKey,
          s: strings,
        ),
      ),
      SplitUnopenable() => const SplitTxLink(originUnopenable: true),
      SplitMissing() => const SplitTxLink(),
    },
  );
}
